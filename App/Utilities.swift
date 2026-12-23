import ApplicationServices
import AppKit
import Observation

/// Enciende y apaga las utilidades. Con todas apagadas no queda nada en marcha.
@MainActor @Observable
final class Utilities {
    static let shared = Utilities()

    enum Duration: Int, CaseIterable, Identifiable {
        case halfHour = 1800, hour = 3600, twoHours = 7200, forever = 0
        var id: Self { self }
        var title: String {
            switch self {
            case .halfHour: "30 min"
            case .hour: "1 hora"
            case .twoHours: "2 horas"
            case .forever: "Sin límite"
            }
        }
    }

    var reversesWheel: Bool { didSet { save(reversesWheel, "reversesWheel") } }
    var reversesMouse: Bool { didSet { save(reversesMouse, "reversesMouse") } }
    var reversesTrackpad: Bool { didSet { save(reversesTrackpad, "reversesTrackpad") } }
    var middleClick: Bool { didSet { save(middleClick, "middleClick") } }
    var middleWithFingers: Bool { didSet { save(middleWithFingers, "middleWithFingers") } }
    var middleWithButtons: Bool { didSet { save(middleWithButtons, "middleWithButtons") } }
    var mouseGestures: Bool { didSet { save(mouseGestures, "mouseGestures") } }
    var duration: Duration {
        didSet {
            defaults.set(duration.rawValue, forKey: "awakeDuration")
            if isAwake { startAwake() }
        }
    }
    var allowsDisplaySleep: Bool {
        didSet {
            defaults.set(allowsDisplaySleep, forKey: "awakeAllowsDisplaySleep")
            if isAwake { startAwake() }
        }
    }

    private(set) var isAwake = false
    /// Nulo si no hay límite.
    private(set) var awakeUntil: Date?
    /// Permiso de Accesibilidad, que macOS exige para cambiar clics y desplazamientos.
    private(set) var isTrusted = AXIsProcessTrusted()
    /// macOS dio el permiso pero no dejó escuchar los eventos.
    private(set) var hasFailed = false

    var needsPermission: Bool { !options.isEmpty && !isTrusted }
    private var options: InputTap.Options {
        .init(reversesMouse: reversesWheel && reversesMouse, reversesTrackpad: reversesWheel && reversesTrackpad,
              threeFingers: middleClick && middleWithFingers, buttonChord: middleClick && middleWithButtons,
              buttonGestures: mouseGestures)
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var tap: InputTap?
    @ObservationIgnored private let trackpad = Trackpad()
    @ObservationIgnored private var tapOptions = InputTap.Options()
    @ObservationIgnored private var awake: Awake?
    @ObservationIgnored private var awakeEnd: Task<Void, Never>?

    private init() {
        reversesWheel = defaults.bool(forKey: "reversesWheel")
        reversesMouse = defaults.object(forKey: "reversesMouse") as? Bool ?? true
        reversesTrackpad = defaults.bool(forKey: "reversesTrackpad")
        middleClick = defaults.bool(forKey: "middleClick")
        middleWithFingers = defaults.object(forKey: "middleWithFingers") as? Bool ?? true
        middleWithButtons = defaults.bool(forKey: "middleWithButtons")
        mouseGestures = defaults.bool(forKey: "mouseGestures")
        duration = Duration(rawValue: defaults.object(forKey: "awakeDuration") as? Int ?? Duration.hour.rawValue) ?? .hour
        allowsDisplaySleep = defaults.bool(forKey: "awakeAllowsDisplaySleep")
        // macOS avisa cuando cambia el permiso: no hace falta ir preguntando.
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                // El aviso llega un instante antes de que el cambio sea efectivo.
                try? await Task.sleep(for: .milliseconds(400))
                self?.refreshPermission()
            }
        }
        applyInput()
    }

    // MARK: Ratón y trackpad

    private func save(_ isOn: Bool, _ key: String) {
        defaults.set(isOn, forKey: key)
        if isOn && !options.isEmpty && !AXIsProcessTrusted() { requestPermission() }
        refreshPermission()
    }

    func requestPermission() {
        // La constante de Apple no se puede usar desde Swift 6; este es su valor.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func refreshPermission() {
        let new = AXIsProcessTrusted()
        if new != isTrusted { isTrusted = new }
        applyInput()
    }

    private func applyInput() {
        let wanted = isTrusted ? options : .init()
        guard wanted != tapOptions else { return }
        trackpad.stop()
        tap?.stop()
        tap = nil
        tapOptions = .init()
        var failed = false
        if !wanted.isEmpty {
            let new = InputTap(options: wanted)
            if new.start() {
                tap = new
                tapOptions = wanted
                if wanted.threeFingers { failed = !trackpad.start { new.trackpadChanged(fingers: $0, center: $1) } }
            } else { failed = true }
        }
        if failed != hasFailed { hasFailed = failed }
    }

    /// Al salir de Brisa: macOS lo retira todo, pero un gesto a medias hay que terminarlo antes.
    func stopAll() {
        trackpad.stop()
        tap?.stop(waits: true)
        tap = nil
        stopAwake()
    }

    // MARK: Apps que hacen lo mismo

    enum Kind: CaseIterable { case wheel, middleClick }
    private(set) var rivals: [Kind: NSRunningApplication] = [:]

    /// Dos apps invirtiendo la rueda se anulan, y dos clics centrales se duplican.
    func refreshRivals() {
        let known: [Kind: Set<String>] = [
            .wheel: ["com.pilotmoon.scroll-reverser", "com.caldis.mos", "com.theron.unnaturalscrollwheels", "com.lujjjh.linearmouse"],
            .middleClick: ["com.fcatus.middleclick", "art.ginzburg.middleclick", "com.rouge41.middleclick"],
        ]
        let running = NSWorkspace.shared.runningApplications
        rivals = known.compactMapValues { ids in running.first { !$0.isTerminated && ids.contains($0.bundleIdentifier?.lowercased() ?? "") } }
    }

    func quitRival(_ kind: Kind) {
        rivals[kind]?.terminate()
        Task {
            try? await Task.sleep(for: .seconds(1))
            refreshRivals()
        }
    }

    // MARK: Mantener despierto

    func toggleAwake() { if isAwake { stopAwake() } else { startAwake() } }

    private func startAwake() {
        stopAwake()
        let seconds = duration == .forever ? nil : TimeInterval(duration.rawValue)
        guard let new = Awake(seconds: seconds, allowsDisplaySleep: allowsDisplaySleep) else { return }
        awake = new
        isAwake = true
        guard let seconds else { return }
        awakeUntil = .now.addingTimeInterval(seconds)
        // Quien lo corta es macOS; esto solo pone al día el botón.
        awakeEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(1))
            if !Task.isCancelled { self?.stopAwake() }
        }
    }

    private func stopAwake() {
        awakeEnd?.cancel()
        awakeEnd = nil
        awake?.stop()
        awake = nil
        isAwake = false
        awakeUntil = nil
    }

    var awakeStatus: String {
        guard isAwake else { return "Apagado" }
        return awakeUntil.map { "Hasta las \($0.formatted(date: .omitted, time: .shortened))" } ?? "Hasta que lo apagues"
    }
}
