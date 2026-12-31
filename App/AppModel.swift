import AppKit
import Observation
import SwiftUI

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var items: [CleanupItem] = [] { didSet { split = CleanupSplit(items) } }
    private(set) var split = CleanupSplit()
    private(set) var isWorking = false
    private(set) var hasScanned = false
    private(set) var hasFullDiskAccess = false
    /// Mientras se limpia: lo que se vaya de la lista se va con el viento.
    private(set) var isCleaning = false
    /// La app que se está desinstalando, por lo mismo.
    private(set) var leaving: InstalledApp.ID?
    /// Se pidió cerrarla desde Limpiar y sigue abierta.
    private(set) var stubborn: pid_t?
    /// Lo marca Proyectos mientras lleva carpetas a la papelera.
    var isRemovingFolders = false
    private(set) var report: CleanupReport?
    /// Lo que paró la última limpieza antes de empezar.
    private(set) var stopped: [CleanupReport.Failure] = []
    private(set) var selection: Set<CleanupItem.ID> = []
    /// Inicio lo pide para que Limpiar baje hasta «Revísalo antes».
    var opensReview = false

    private(set) var installed: [InstalledApp] = []

    private let home = FileManager.default.homeDirectoryForCurrentUser

    private init() {}

    // MARK: Limpieza

    var suggestedBytes: Int64 { split.ready.bytes }
    /// Por debajo de esto no compensa molestar.
    var isWorthCleaning: Bool { suggestedBytes >= 50_000_000 }
    var selectedItems: [CleanupItem] { items.filter { selection.contains($0.id) } }

    private var running: [RunningApp] {
        NSWorkspace.shared.runningApplications.map(Self.described)
    }
    private static func described(_ app: NSRunningApplication) -> RunningApp { RunningApp(bundleID: app.bundleIdentifier ?? "", name: app.localizedName ?? "") }

    func scan() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        await performScan()
    }

    /// Tras limpiar, lo que ya no está se va con el viento; al analizar, cambia sin más.
    private func performScan(leaving animation: Animation? = nil) async {
        let home = home, running = running, isDeveloper = DeveloperTools.isOn
        let result = await Task.detached(priority: .userInitiated) {
            // Quien no programa no espera a Xcode.
            (CleanupScanner(policy: SafetyPolicy(home: home), simulators: { isDeveloper ? Simulators.all() : [] }, orphans: .live(home: home)).scan(running: running)
                .filter { isDeveloper || !$0.category.isForDevelopers }.map(Self.withReadableName),
             (try? FileManager.default.contentsOfDirectory(atPath: home.appending(path: SafetyPolicy.trashRoot).path)) != nil)
        }.value
        withAnimation(animation) { (items, hasFullDiskAccess) = result }
        selection = Set(items.filter(\.isSuggested).map(\.id))
        stopped = []
        hasScanned = true
        // Recorrer las carpetas deja memoria libre retenida: se devuelve a macOS.
        malloc_zone_pressure_relief(nil, 0)
        Monitor.shared.sampleDisk()
    }

    /// "com.spotify.client" no le dice nada a casi nadie; "Spotify" sí.
    private nonisolated static func withReadableName(_ item: CleanupItem) -> CleanupItem {
        // Su app ya no está para preguntarle el nombre: se saca del identificador, que se queda en el detalle.
        if item.category == .orphans {
            var item = item
            (item.name, item.detail) = (Orphans.readableName(item.name), "\(item.name)\n\(item.detail)")
            return item
        }
        guard item.name.split(separator: ".").count >= 3,
              let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.name) else { return item }
        var item = item
        item.name = app.deletingPathExtension().lastPathComponent
        return item
    }

    /// Lo que cambia la persona al marcar: lo que se contaba de antes ya no viene a cuento.
    func select(_ new: Set<CleanupItem.ID>) {
        guard !isWorking else { return }
        selection = new
        dismissReport()
    }

    /// Deja marcado solo lo que se libera sin riesgo, para verlo en Limpiar.
    func selectSuggested() { select(Set(split.ready.map(\.id))) }

    /// Limpia lo marcado. Antes repite siempre el simulacro: si algo no se puede limpiar, no borra nada, lo desmarca y lo cuenta.
    func cleanSelection() async {
        let chosen = selectedItems
        guard !isWorking, !chosen.isEmpty else { return }
        (isWorking, isCleaning) = (true, true)
        defer { (isWorking, isCleaning) = (false, false) }
        dismissReport()
        let home = home
        let problems = await Task.detached(priority: .userInitiated) { [running] in
            Cleaner.problems(chosen, policy: SafetyPolicy(home: home), orphans: .live(home: home), running: running)
        }.value
        guard problems.isEmpty else {
            selection.subtract(problems.keys)
            // Pasa a «no se pueden limpiar ahora», donde se puede cerrar su app.
            for index in items.indices { if let problem = problems[items[index].id] { items[index].blockedReason = problem } }
            stopped = chosen.compactMap { item in problems[item.id].map { .init(name: item.name, message: $0) } }
            return
        }
        let done = await Task.detached(priority: .userInitiated) { [running] in
            Cleaner(policy: SafetyPolicy(home: home), orphans: .live(home: home)).run(chosen, running: running)
        }.value
        await performScan(leaving: Wind.gap)
        // Acaba de limpiar: lo siguiente lo marca quien quiera.
        selection = []
        report = done
    }

    /// La app abierta que no deja limpiar un elemento, si se puede cerrar desde aquí.
    func blocker(of item: CleanupItem) -> NSRunningApplication? {
        guard item.blockedReason != nil, case .file(let url) = item.target else { return nil }
        return NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy != .prohibited && CleanupScanner.blockedReason(folder: url.lastPathComponent, category: item.category, running: [Self.described(app)]) != nil
                && !ProcessTable.isProtected(path: app.bundleURL?.path ?? "", bundleID: app.bundleIdentifier ?? "", own: Bundle.main.bundleIdentifier)
        }
        .min { ($0.activationPolicy.rawValue, $0.processIdentifier) < ($1.activationPolicy.rawValue, $1.processIdentifier) }
    }

    /// Cierre normal, porque puede pedir que guardes. Al cerrarse vuelve a mirar, sin tocar lo que hubiera marcado.
    func quit(_ app: NSRunningApplication) async {
        guard !isWorking else { return }
        stubborn = nil
        app.terminate()
        guard await app.hasQuit(within: 10) else { return stubborn = app.processIdentifier }
        let kept = selection, wasReady = Set(items.filter { $0.blockedReason == nil }.map(\.id))
        await scan()
        // Lo que acaba de quedar libre viene marcado solo si no hay riesgo.
        selection = Set(items.filter { kept.contains($0.id) || ($0.isSuggested && !wasReady.contains($0.id)) }.map(\.id))
    }

    func dismissReport() { (report, stopped) = (nil, []) }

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

    /// Cierre normal: la app puede pedir que guardes.
    func quit(_ app: InstalledApp) { NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() } }

    /// Los restos que hoy no se podrían mover, sin tocar nada.
    func uninstallProblems(_ app: InstalledApp, leftovers: [Leftover]) async -> [Leftover] {
        let uninstaller = Uninstaller(home: home)
        return await inBackground(.userInitiated) { leftovers.filter { !uninstaller.canTrash($0) } }
    }

    func uninstall(_ app: InstalledApp, leftovers: [Leftover]) async -> UninstallOutcome {
        guard app.bundleID != Bundle.main.bundleIdentifier else { return .init(title: String(localized: "Brisa no puede desinstalarse a sí misma.")) }
        guard !isOpen(app) else { return .init(title: String(localized: "\(app.name) está abierta. Ciérrala y vuelve a intentarlo.")) }
        let uninstaller = Uninstaller(home: home)
        leaving = app.id
        defer { leaving = nil }
        let result = await Task.detached { Result { try uninstaller.uninstall(app, leftovers: leftovers) } }.value
        switch result {
        case .success(let failures):
            withAnimation(Wind.gap) { installed.removeAll { $0.id == app.id } }
            return .init(title: String(localized: "\(app.name) está en la papelera"), line: String(localized: "El espacio se libera cuando la vacíes."), failures: failures, isDone: true)
        case .failure(let error):
            return .init(title: String(localized: "No se pudo mover \(app.name)"), line: String(localized: "\(error.localizedDescription) Puedes arrastrarla a la papelera desde Finder."))
        }
    }
}

/// Cómo acabó una desinstalación.
struct UninstallOutcome {
    let title: String
    var line: String?
    /// Restos que no se pudieron mover.
    var failures: [String] = []
    var isDone = false
}

/// Qué ofrecen Inicio y el panel. `review`: poco que limpiar sin pensar, pero mucho que quizá sobre.
enum Offer {
    case looking, safe, review, upToDate

    @MainActor init(_ model: AppModel) {
        self = !model.hasScanned ? .looking : model.isWorthCleaning ? .safe : model.split.review.bytes >= 1_000_000_000 ? .review : .upToDate
    }
}
