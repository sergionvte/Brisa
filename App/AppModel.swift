import AppKit
import Observation

struct AppUsage: Identifiable {
    let id: pid_t
    let app: NSRunningApplication
    let name: String
    let icon: NSImage
    let bytes: UInt64
    let lastUsed: Date
    let isProtected: Bool

    static let idleAfter: TimeInterval = 30 * 60
    var isIdle: Bool { !isProtected && !app.isActive && Date.now.timeIntervalSince(lastUsed) > Self.idleAfter }
}

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var memory = MemorySnapshot()
    private(set) var disk = DiskSnapshot()
    private(set) var cpu = 0.0
    private(set) var apps: [AppUsage] = []
    /// Apps a las que se pidió cerrar y siguen abiertas pasados unos segundos.
    private(set) var stubborn: Set<pid_t> = []

    private(set) var items: [CleanupItem] = []
    private(set) var isWorking = false
    private(set) var hasScanned = false
    private(set) var hasFullDiskAccess = false
    private(set) var report: CleanupReport?
    var selection: Set<CleanupItem.ID> = []

    private(set) var installed: [InstalledApp] = []

    private let home = FileManager.default.homeDirectoryForCurrentUser
    @ObservationIgnored private var lastUsed: [pid_t: Date] = [:]
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    @ObservationIgnored private let started = Date.now
    @ObservationIgnored private var ticks: CPUTicks?

    private init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let pid = app?.processIdentifier else { return }
            MainActor.assumeIsolated { self?.lastUsed[pid] = .now }
        }
        Task { [weak self] in
            var tick = 0
            while let self {
                // Con la ventana tapada o cerrada basta con mantener al día el icono de la barra.
                let isOnScreen = NSApp?.windows.contains { $0.canBecomeKey && $0.occlusionState.contains(.visible) } == true
                if isOnScreen || tick % 5 == 0 { self.refreshStats() }
                if tick % (isOnScreen ? 2 : 30) == 0 { await self.refreshApps() }
                tick += 1
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    // MARK: Estado

    private func refreshStats() {
        if let memory = SystemStats.memory(), memory != self.memory { self.memory = memory }
        if let disk = SystemStats.disk(), disk != self.disk { self.disk = disk }
        if let now = SystemStats.cpuTicks() {
            if let ticks { cpu = now.usage(since: ticks) }
            ticks = now
        }
    }

    func refreshApps() async {
        let usage = await Task.detached(priority: .utility) { ProcessTable.memoryByApp() }.value
        var seen: [String: AppUsage] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy != .prohibited && !app.isTerminated {
            let pid = app.processIdentifier
            guard let executable = ProcessTable.path(of: pid), let path = ProcessTable.appPath(of: executable) else { continue }
            let isProtected = ProcessTable.isProtected(path: path, bundleID: app.bundleIdentifier ?? "", own: Bundle.main.bundleIdentifier)
            // Los agentes internos de macOS solo serían ruido.
            if isProtected && app.activationPolicy != .regular { continue }
            // Un auxiliar no sustituye a la app que lo contiene.
            if let known = seen[path], known.app.activationPolicy == .regular || app.activationPolicy != .regular { continue }
            seen[path] = AppUsage(
                id: pid, app: app, name: app.localizedName ?? URL(filePath: path).deletingPathExtension().lastPathComponent,
                icon: icon(for: path), bytes: usage[path] ?? 0,
                lastUsed: app.isActive ? .now : lastUsed[pid] ?? max(started, app.launchDate ?? started), isProtected: isProtected)
        }
        apps = seen.values.sorted { $0.bytes > $1.bytes }
        stubborn.formIntersection(apps.map(\.id))
    }

    private func icon(for path: String) -> NSImage {
        if let icon = icons[path] { return icon }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icons[path] = icon
        return icon
    }

    // MARK: Cerrar

    /// Cierre normal: la app puede pedir que guardes.
    func quit(_ usage: AppUsage) {
        guard !usage.isProtected else { return }
        usage.app.terminate()
        Task {
            try? await Task.sleep(for: .seconds(4))
            if !usage.app.isTerminated { stubborn.insert(usage.id) }
            await refreshApps()
        }
    }

    func forceQuit(_ usage: AppUsage) {
        guard !usage.isProtected else { return }
        usage.app.forceTerminate()
        Task {
            try? await Task.sleep(for: .seconds(1))
            await refreshApps()
        }
    }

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
        let home = home, running = running
        let result = await Task.detached(priority: .userInitiated) {
            (CleanupScanner(policy: SafetyPolicy(home: home), orphans: .live(home: home)).scan(running: running),
             (try? FileManager.default.contentsOfDirectory(atPath: home.appending(path: SafetyPolicy.trashRoot).path)) != nil)
        }.value
        (items, hasFullDiskAccess) = result
        selection = Set(items.filter(\.isSuggested).map(\.id))
        hasScanned = true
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
        let warning = !permanent.isEmpty ? "Entiendo que \(permanent.count) elementos no se podrán recuperar"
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
