import AppKit
import Observation

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var items: [CleanupItem] = []
    private(set) var isWorking = false
    private(set) var hasScanned = false
    private(set) var hasFullDiskAccess = false
    private(set) var report: CleanupReport?
    var selection: Set<CleanupItem.ID> = []

    private(set) var installed: [InstalledApp] = []

    private let home = FileManager.default.homeDirectoryForCurrentUser

    private init() {}

    // MARK: Limpieza

    var suggestedBytes: Int64 { items.filter(\.isSuggested).reduce(0) { $0 + $1.bytes } }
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

    /// Simulacro de la limpieza, elemento a elemento.
    func preview(_ chosen: [CleanupItem]) async -> Preview {
        let home = home, running = running
        let problems = await Task.detached(priority: .userInitiated) {
            let cleaner = Cleaner(policy: SafetyPolicy(home: home), operations: .dryRun, orphans: .live(home: home))
            return chosen.map { cleaner.run([$0], running: running).failures.first?.message }
        }.value
        func rows(permanent: Bool) -> [Preview.Row] {
            zip(chosen, problems).filter { $0.0.category.isPermanent == permanent }.map { item, problem in
                Preview.Row(name: item.name, detail: "\(item.category.title), \(item.detail)", bytes: item.bytes, problem: problem)
            }
        }
        let trash = rows(permanent: false), permanent = rows(permanent: true)
        func total(_ rows: [Preview.Row]) -> Int64 { rows.filter { $0.problem == nil }.reduce(0) { $0 + ($1.bytes ?? 0) } }
        var parts: [String] = []
        if !trash.isEmpty { parts.append("\(total(trash).asSize) irían a la papelera y se podrían recuperar.") }
        if !permanent.isEmpty { parts.append("\(total(permanent).asSize) se borrarían para siempre.") }
        let hasOrphans = chosen.contains { $0.category == .orphans }
        let warning = !permanent.isEmpty ? permanent.count == 1 ? "Entiendo que ese elemento no se podrá recuperar" : "Entiendo que \(permanent.count) elementos no se podrán recuperar"
            : hasOrphans ? "He comprobado que no necesito los datos de esas apps" : nil
        return Preview(summary: parts.joined(separator: " "), groups: [
            .init(title: "Se borran para siempre", symbol: "exclamationmark.triangle.fill", isRisky: true, rows: permanent),
            .init(title: "Van a la papelera", symbol: "trash", rows: trash),
        ], warning: warning,
           action: permanent.isEmpty ? "Mover a la papelera" : "Limpiar y borrar") { Task { await self.clean(chosen) } }
    }

    func dismissReport() { report = nil }

    // MARK: Desinstalar

    func loadInstalled() async {
        let uninstaller = Uninstaller(home: home)
        installed = await Task.detached { uninstaller.installedApps() }.value
        for app in installed {
            let bytes = await Task.detached(priority: .utility) { CleanupScanner.size(of: app.url) }.value
            if Task.isCancelled { return }
            if let index = installed.firstIndex(where: { $0.id == app.id }) { installed[index].bytes = bytes }
        }
    }

    func leftovers(of app: InstalledApp) async -> [Leftover] {
        let uninstaller = Uninstaller(home: home), installed = installed
        return await Task.detached { uninstaller.leftovers(of: app, installed: installed) }.value
    }

    func isOpen(_ app: InstalledApp) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty }

    /// Devuelve el mensaje para el usuario.
    func uninstall(_ app: InstalledApp, leftovers: [Leftover]) async -> String {
        guard app.bundleID != Bundle.main.bundleIdentifier else { return "Brisa no puede desinstalarse a sí misma." }
        guard !isOpen(app) else {
            return "\(app.name) está abierta. Ciérrala y vuelve a intentarlo."
        }
        let uninstaller = Uninstaller(home: home)
        let result = await Task.detached { Result { try uninstaller.uninstall(app, leftovers: leftovers) } }.value
        switch result {
        case .success(let failures):
            installed.removeAll { $0.id == app.id }
            return failures.isEmpty ? "\(app.name) está en la papelera."
                : "\(app.name) está en la papelera, pero no se pudo mover: \(failures.joined(separator: ", "))."
        case .failure(let error):
            return "No se pudo mover \(app.name): \(error.localizedDescription) Puedes arrastrarla a la papelera desde Finder."
        }
    }
}
