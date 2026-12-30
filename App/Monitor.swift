import AppKit
import Observation
import SwiftUI

struct AppUsage: Identifiable, Equatable {
    let id: pid_t
    let app: NSRunningApplication
    let name: String
    let icon: NSImage
    let bytes: UInt64
    let isIdle: Bool
    let isProtected: Bool

    static let idleAfter: TimeInterval = 30 * 60
}

/// Medidores en vivo. Solo trabaja mientras hay algo que mirar: con la ventana y el panel cerrados no hay
/// temporizadores, y macOS avisa si la memoria se queda justa.
@MainActor @Observable
final class Monitor {
    static let shared = Monitor()
    static let historyLength = 60

    private(set) var memory = MemorySnapshot()
    private(set) var pressure = MemorySnapshot.Pressure.normal
    private(set) var disk = DiskSnapshot()
    /// En pasos de 1 %, que es lo que se muestra.
    private(set) var cpu = 0.0
    private(set) var cpuHistory: [Double] = []
    private(set) var memoryHistory: [Double] = []
    private(set) var apps: [AppUsage] = []
    /// Falso mientras `apps` sea de la última vez que se miró y no de ahora.
    private(set) var appsAreFresh = false
    /// Apps a las que se pidió cerrar y siguen abiertas pasados unos segundos.
    private(set) var stubborn: Set<pid_t> = []

    /// Las que alguien ha pedido cerrar aquí: solo esas se van con el viento.
    private(set) var asked: Set<pid_t> = []

    private struct Entry {
        let app: NSRunningApplication
        let path: String
        let name: String
        let isProtected: Bool
    }

    @ObservationIgnored private var watched = (window: false, panel: false, apps: false)
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var ticks: CPUTicks?
    @ObservationIgnored private let table = ProcessTable()
    /// Preguntar a macOS por cada app es lo caro: solo se repite cuando se abre, se cierra o se activa alguna.
    @ObservationIgnored private var catalog: [Entry]?
    @ObservationIgnored private var lastUsed: [pid_t: Date] = [:]
    @ObservationIgnored private let started = Date.now
    @ObservationIgnored private var appsObservation: NSKeyValueObservation?
    @ObservationIgnored private let pressureSource = DispatchSource.makeMemoryPressureSource(eventMask: .all, queue: .main)

    private init() {
        appsObservation = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            Task { @MainActor in self?.catalog = nil }
        }
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
                MainActor.assumeIsolated {
                    if let pid { self?.lastUsed[pid] = .now }
                    self?.catalog = nil
                }
            }
        }
        pressureSource.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.sampleMemory() } }
        pressureSource.activate()
        sampleMemory()
        sampleDisk()
    }

    // MARK: Ritmo

    /// `apps`: la lista de apps está a la vista, en la ventana o en el panel. Leerla es lo más caro, así que si no, no se hace.
    func watch(window: Bool, panel: Bool, apps: Bool) {
        guard watched != (window, panel, apps) else { return }
        watched = (window, panel, apps)
        if !apps && appsAreFresh { appsAreFresh = false }
        loop?.cancel()
        loop = nil
        guard window || panel else { return }
        let interval = Duration.seconds(panel ? 1 : 2), appsEvery = panel ? 2 : 3
        ticks = SystemStats.cpuTicks()
        loop = Task { [weak self] in
            if apps { await self?.refreshApps() }
            // Una primera muestra corta, para no enseñar un procesador a cero.
            try? await Task.sleep(for: .milliseconds(300))
            var tick = 1
            while !Task.isCancelled {
                guard let self else { return }
                sampleMemory()
                sampleCPU()
                if tick % 10 == 0 { sampleDisk() }
                if apps && tick % appsEvery == 0 { await refreshApps() }
                tick += 1
                try? await Task.sleep(for: interval, tolerance: interval / 10)
            }
        }
    }

    private func sampleMemory() {
        guard let new = SystemStats.memory() else { return }
        if new.pressure != pressure { pressure = new.pressure }
        // Cambios que no se verían no merecen un redibujado.
        if new.used.distance(to: memory.used).magnitude > 10 << 20 || new.total != memory.total { memory = new }
        if loop != nil { append(new.fraction, to: \.memoryHistory) }
    }

    private func sampleCPU() {
        guard let now = SystemStats.cpuTicks() else { return }
        defer { ticks = now }
        guard let ticks else { return }
        let usage = now.usage(since: ticks), rounded = (usage * 100).rounded() / 100
        if rounded != cpu { cpu = rounded }
        append(usage, to: \.cpuHistory)
    }

    func sampleDisk() {
        Task {
            let new = await Task.detached(priority: .utility) { SystemStats.disk() }.value
            if let new, new.free.distance(to: disk.free).magnitude > 10_000_000 || new.total != disk.total { disk = new }
        }
    }

    private func append(_ value: Double, to history: ReferenceWritableKeyPath<Monitor, [Double]>) {
        self[keyPath: history] = self[keyPath: history].suffix(Self.historyLength - 1) + [value]
    }

    // MARK: Apps

    func refreshApps() async {
        let entries = catalog ?? makeCatalog()
        catalog = entries
        let usage = await table.memoryByApp()
        let new = entries.filter { !$0.app.isTerminated }.map { entry in
            let pid = entry.app.processIdentifier
            let last = lastUsed[pid] ?? max(started, entry.app.launchDate ?? started)
            // De 1 MB en 1 MB: más precisión solo haría parpadear la lista.
            return AppUsage(id: pid, app: entry.app, name: entry.name, icon: Icons.icon(for: entry.path),
                            bytes: ((usage[entry.path] ?? 0) >> 20) << 20,
                            isIdle: !entry.isProtected && !entry.app.isActive && Date.now.timeIntervalSince(last) > AppUsage.idleAfter,
                            isProtected: entry.isProtected)
        }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }
        if new != apps {
            let left = Set(apps.map(\.id)).subtracting(new.map(\.id))
            withAnimation(left.isDisjoint(with: asked) ? nil : Wind.gap) { apps = new }
        }
        if watched.apps && !appsAreFresh { appsAreFresh = true }
        let remaining = stubborn.intersection(new.map(\.id))
        if remaining != stubborn { stubborn = remaining }
    }

    private func makeCatalog() -> [Entry] {
        var seen: [String: Entry] = [:]
        let running = NSWorkspace.shared.runningApplications
        // Las apps cerradas no se recuerdan: macOS puede dar su número a otra.
        let alive = Set(running.map(\.processIdentifier))
        lastUsed = lastUsed.filter { alive.contains($0.key) }
        for app in running where app.activationPolicy != .prohibited && !app.isTerminated {
            guard let executable = ProcessTable.path(of: app.processIdentifier), let path = ProcessTable.appPath(of: executable) else { continue }
            let isProtected = ProcessTable.isProtected(path: path, bundleID: app.bundleIdentifier ?? "", own: Bundle.main.bundleIdentifier)
            // Los agentes internos de macOS solo serían ruido.
            if isProtected && app.activationPolicy != .regular { continue }
            // Un auxiliar no sustituye a la app que lo contiene.
            if let known = seen[path], known.app.activationPolicy == .regular || app.activationPolicy != .regular { continue }
            seen[path] = Entry(app: app, path: path, name: app.localizedName ?? URL(filePath: path).deletingPathExtension().lastPathComponent,
                               isProtected: isProtected)
        }
        return Array(seen.values)
    }

    /// Cierre normal: la app puede pedir que guardes.
    func quit(_ usage: AppUsage) {
        guard !usage.isProtected else { return }
        asked.insert(usage.id)
        usage.app.terminate()
        Task {
            if await !usage.app.hasQuit(within: 4) { stubborn.insert(usage.id) }
            await refreshApps()
        }
    }

    func forceQuit(_ usage: AppUsage) {
        guard !usage.isProtected else { return }
        asked.insert(usage.id)
        usage.app.forceTerminate()
        Task {
            _ = await usage.app.hasQuit(within: 2)
            await refreshApps()
        }
    }
}

extension NSRunningApplication {
    /// Espera a que se cierre, sin pasar de esos segundos.
    @MainActor func hasQuit(within seconds: Double) async -> Bool {
        let end = Date.now.addingTimeInterval(seconds)
        while !isTerminated && Date.now < end { try? await Task.sleep(for: .milliseconds(200)) }
        return isTerminated
    }
}

/// Iconos reducidos al tamaño en que se ven: los originales ocupan varios MB cada uno.
@MainActor enum Icons {
    private static var cache: [String: NSImage] = [:]
    private static let side = 40.0

    static func icon(for path: String) -> NSImage {
        if let icon = cache[path] { return icon }
        let original = NSWorkspace.shared.icon(forFile: path), pixels = Int(side * 2)
        let small = NSImage(size: NSSize(width: side, height: side))
        if let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            bitmap.size = small.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            original.draw(in: NSRect(origin: .zero, size: small.size))
            NSGraphicsContext.restoreGraphicsState()
            small.addRepresentation(bitmap)
        }
        cache[path] = small
        return small
    }
}
