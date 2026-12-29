import AppKit
import Observation

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var items: [CleanupItem] = [] { didSet { split = CleanupSplit(items) } }
    private(set) var split = CleanupSplit()
    private(set) var isWorking = false
    private(set) var hasScanned = false
    private(set) var hasFullDiskAccess = false
    private(set) var report: CleanupReport?
    var selection: Set<CleanupItem.ID> = []
    /// Inicio lo pide para que Limpiar baje hasta «Revísalo antes».
    var opensReview = false
    /// El panel de la barra lo pide para que Inicio enseñe la vista previa nada más abrirse.
    var opensPreview = false

    private(set) var installed: [InstalledApp] = []

    private let home = FileManager.default.homeDirectoryForCurrentUser

    private init() {}

    // MARK: Limpieza

    var suggestedBytes: Int64 { split.ready.bytes }
    /// Por debajo de esto no compensa molestar.
    var isWorthCleaning: Bool { suggestedBytes >= 50_000_000 }
    var selectedItems: [CleanupItem] { items.filter { selection.contains($0.id) } }

    private var running: [RunningApp] {
        NSWorkspace.shared.runningApplications.map { RunningApp(bundleID: $0.bundleIdentifier ?? "", name: $0.localizedName ?? "") }
    }

    func scan() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        await performScan()
    }

    private func performScan() async {
        let home = home, running = running, isDeveloper = DeveloperTools.isOn
        let result = await Task.detached(priority: .userInitiated) {
            // Quien no programa no espera a Xcode.
            (CleanupScanner(policy: SafetyPolicy(home: home), simulators: { isDeveloper ? Simulators.all() : [] }, orphans: .live(home: home)).scan(running: running)
                .filter { isDeveloper || !$0.category.isForDevelopers }.map(Self.withReadableName),
             (try? FileManager.default.contentsOfDirectory(atPath: home.appending(path: SafetyPolicy.trashRoot).path)) != nil)
        }.value
        (items, hasFullDiskAccess) = result
        selection = Set(items.filter(\.isSuggested).map(\.id))
        hasScanned = true
        // Recorrer las carpetas deja memoria libre retenida: se devuelve a macOS.
        malloc_zone_pressure_relief(nil, 0)
        Monitor.shared.sampleDisk()
    }

    /// "com.spotify.client" no le dice nada a casi nadie; "Spotify" sí.
    private nonisolated static func withReadableName(_ item: CleanupItem) -> CleanupItem {
        guard item.name.split(separator: ".").count >= 3,
              let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.name) else { return item }
        var item = item
        item.name = app.deletingPathExtension().lastPathComponent
        return item
    }

    func clean(_ chosen: [CleanupItem]) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        let home = home, running = running
        report = await Task.detached(priority: .userInitiated) {
            Cleaner(policy: SafetyPolicy(home: home), orphans: .live(home: home)).run(chosen, running: running)
        }.value
        await performScan()
    }

    /// Simulacro de la limpieza, elemento a elemento. Nulo si ya hay algo en marcha.
    func preview(_ chosen: [CleanupItem]) async -> Preview? {
        guard !isWorking else { return nil }
        isWorking = true
        defer { isWorking = false }
        let home = home, running = running
        let problems = await Task.detached(priority: .userInitiated) {
            let cleaner = Cleaner(policy: SafetyPolicy(home: home), operations: .dryRun, orphans: .live(home: home))
            return chosen.map { cleaner.run([$0], running: running).failures.first?.message }
        }.value
        let planned = Array(zip(chosen, problems))
        // Solo se ejecuta lo que se anuncia: lo que sale como «se saltará» no se intenta después.
        let approved = planned.filter { $0.1 == nil }.map(\.0)
        func rows(_ fate: CleanupFate) -> [Preview.Row] {
            planned.filter { $0.0.fate == fate }.map { item, problem in
                Preview.Row(name: item.name, detail: item.detail == item.category.title ? item.detail : "\(item.category.title), \(item.detail)", bytes: item.bytes, problem: problem)
            }
        }
        // Lo que se libera, resumido por tipo: el detalle está a un clic.
        let freed = CleanupCategory.allCases.map { category in
            Preview.Group(title: category.title, mark: .category(category.icon), rows: planned.filter { $0.0.fate == .freed && $0.0.category == category }.map { item, problem in
                Preview.Row(name: item.name, bytes: item.bytes, problem: problem)
            })
        }
        let lost = approved.count { $0.fate == .lost }
        let warning: Preview.Warning? = if lost > 0 {
            .init(text: lost == 1 ? String(localized: "Entiendo que ese elemento no se podrá recuperar") : String(localized: "Entiendo que \(lost) elementos no se podrán recuperar"), isDanger: true)
        } else if approved.contains(where: { $0.category == .orphans }) {
            .init(text: String(localized: "He comprobado que no necesito los datos de esas apps"), isDanger: false)
        } else { nil }
        return Preview(text: .cleanup(planned.map { .init(bytes: $0.0.bytes, fate: $0.0.fate, isSkipped: $0.1 != nil) }), groups: [
            .init(title: String(localized: "Se borran para siempre"), mark: .loss, rows: rows(.lost)),
        ] + freed + [
            .init(title: String(localized: "Van a la papelera"), mark: .trash, rows: rows(.trashed)),
        ], warning: warning) { Task { await self.clean(approved) } }
    }

    func dismissReport() { report = nil }

    // MARK: Desinstalar

    func loadInstalled() async {
        let uninstaller = Uninstaller(home: home)
        let known = installed
        installed = await inBackground(.userInitiated) { uninstaller.installedApps().map { $0.keepingSize(from: known) } }
        // Medir una app grande cuesta: solo se repite si se ha actualizado.
        for app in installed where app.bytes == 0 {
            let bytes = await inBackground { CleanupScanner.size(of: app.url) }
            if Task.isCancelled { return }
            if let index = installed.firstIndex(where: { $0.id == app.id }) { installed[index].bytes = bytes }
        }
    }

    func leftovers(of app: InstalledApp) async -> [Leftover] {
        let uninstaller = Uninstaller(home: home), installed = installed
        return await inBackground(.userInitiated) { uninstaller.leftovers(of: app, installed: installed) }
    }

    func isOpen(_ app: InstalledApp) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty }

    /// Devuelve el mensaje para el usuario.
    func uninstall(_ app: InstalledApp, leftovers: [Leftover]) async -> String {
        guard app.bundleID != Bundle.main.bundleIdentifier else { return String(localized: "Brisa no puede desinstalarse a sí misma.") }
        guard !isOpen(app) else {
            return String(localized: "\(app.name) está abierta. Ciérrala y vuelve a intentarlo.")
        }
        let uninstaller = Uninstaller(home: home)
        let result = await Task.detached { Result { try uninstaller.uninstall(app, leftovers: leftovers) } }.value
        switch result {
        case .success(let failures):
            installed.removeAll { $0.id == app.id }
            return failures.isEmpty ? String(localized: "\(app.name) está en la papelera.")
                : String(localized: "\(app.name) está en la papelera, pero no se pudo mover: \(failures.joined(separator: ", ")).")
        case .failure(let error):
            return String(localized: "No se pudo mover \(app.name): \(error.localizedDescription) Puedes arrastrarla a la papelera desde Finder.")
        }
    }
}
