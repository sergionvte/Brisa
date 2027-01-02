import ApplicationServices
import AppKit
import Observation

/// Enciende y apaga las utilidades. Con todas apagadas solo queda el arreglo de los vídeos en pausa, si hay permiso.
@MainActor @Observable
final class Utilities {
    static let shared = Utilities()

    enum Duration: Int, CaseIterable, Identifiable {
        case halfHour = 1800, hour = 3600, twoHours = 7200, forever = 0
        var id: Self { self }
        var title: String {
            switch self {
            case .halfHour: String(localized: "30 min")
            case .hour: String(localized: "1 hora")
            case .twoHours: String(localized: "2 horas")
            case .forever: String(localized: "Sin límite")
            }
        }
    }

    // Un interruptor encendido siempre hace algo: al quitar su última opción se apaga, y al encenderlo sin ninguna vuelve la habitual.
    var reversesWheel: Bool {
        didSet {
            if reversesWheel && !reversesMouse && !reversesTrackpad { reversesMouse = true }
            save(reversesWheel, "reversesWheel")
        }
    }
    var reversesMouse: Bool { didSet { saveOption(reversesMouse, "reversesMouse", of: \.reversesWheel, other: reversesTrackpad) } }
    var reversesTrackpad: Bool { didSet { saveOption(reversesTrackpad, "reversesTrackpad", of: \.reversesWheel, other: reversesMouse) } }
    var middleClick: Bool {
        didSet {
            if middleClick && !middleWithFingers && !middleWithButtons { middleWithFingers = true }
            save(middleClick, "middleClick")
        }
    }
    var middleWithFingers: Bool { didSet { saveOption(middleWithFingers, "middleWithFingers", of: \.middleClick, other: middleWithButtons) } }
    var middleWithButtons: Bool { didSet { saveOption(middleWithButtons, "middleWithButtons", of: \.middleClick, other: middleWithFingers) } }
    var mouseGestures: Bool { didSet { save(mouseGestures, "mouseGestures") } }
    var trackpadEdges: Bool {
        didSet {
            if trackpadEdges && edgeActions.isEmpty { edgeActions.edges = EdgeActions.sides.edges }
            save(trackpadEdges, "trackpadEdges")
        }
    }
    /// Qué hace cada borde y cada esquina.
    var edgeActions: EdgeActions {
        didSet {
            guard edgeActions != oldValue else { return }
            edgeActions.save(to: defaults)
            if edgeActions.isEmpty && trackpadEdges { trackpadEdges = false } else { applyInput() }
        }
    }
    /// Una vibración corta en el trackpad a cada paso.
    var edgesVibrate: Bool { didSet { save(edgesVibrate, "edgesVibrate") } }
    var windowSwitcher: Bool {
        didSet {
            save(windowSwitcher, "windowSwitcher")
            // macOS lo pregunta una sola vez; sin él, el panel enseña iconos.
            if windowSwitcher && !oldValue && !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        }
    }
    var switcherShortcut: SwitchShortcut {
        didSet {
            SwitchShortcut.save(switcherShortcut, in: defaults, "switcher")
            applySwitcher()
        }
    }
    /// Notas en el borde de la pantalla. Accesibilidad solo hace falta para que las casillas lo sean también en Notas.
    var edgeNotes: Bool {
        didSet {
            defaults.set(edgeNotes, forKey: "edgeNotes")
            applyEdges()
            applyShortcuts()
        }
    }
    /// Saca las pestañas y las maneja con el teclado. Sin elegir, no hay ninguno.
    var notesShortcut: SwitchShortcut? {
        didSet {
            SwitchShortcut.save(notesShortcut, in: defaults, "notes")
            applyShortcuts()
        }
    }
    private(set) var notesShortcutFailed = false
    var notesOnLeft: Bool { didSet { saveEdge(notesOnLeft, "notesOnLeft") } }
    /// Archivos a mano en el borde.
    var pocket: Bool { didSet { saveEdge(pocket, "pocket") } }
    var pocketOnLeft: Bool { didSet { saveEdge(pocketOnLeft, "pocketOnLeft") } }
    /// Lo que se saca del bolsillo deja de estar en él.
    var shelfForgets: Bool { didSet { defaults.set(shelfForgets, forKey: "shelfForgets") } }
    /// Lo último que se ha copiado, también en el borde.
    var clipboard: Bool {
        didSet {
            if clipboard { ClipStore.shared.start() } else { ClipStore.shared.stop() }
            saveEdge(clipboard, "clipboard")
            applyShortcuts()
        }
    }
    var clipboardOnLeft: Bool { didSet { saveEdge(clipboardOnLeft, "clipboardOnLeft") } }
    /// Abre la lista desde cualquier app. Sin elegir, no hay ninguno.
    var clipboardShortcut: SwitchShortcut? {
        didSet {
            SwitchShortcut.save(clipboardShortcut, in: defaults, "clipboard")
            applyShortcuts()
        }
    }
    private(set) var clipboardShortcutFailed = false
    /// Vale para todo lo que asoma por los bordes.
    var notesHideInFullScreen: Bool {
        didSet {
            defaults.set(notesHideInFullScreen, forKey: "notesHideInFullScreen")
            edges.values.forEach { $0.hidesInFullScreen = notesHideInFullScreen }
        }
    }
    /// Mientras se elige uno nuevo no actúa ninguno, ni siquiera el ⌘ Tab de macOS.
    @ObservationIgnored var isChoosingShortcut = false { didSet {
        guard isChoosingShortcut != oldValue else { return }
        applySwitcher()
        applyShortcuts()
    } }
    var duration: Duration {
        didSet {
            defaults.set(duration.rawValue, forKey: "awakeDuration")
            if isAwake { startAwake() }
        }
    }
    var allowsDisplaySleep: Bool {
        didSet {
            defaults.set(allowsDisplaySleep, forKey: "awakeAllowsDisplaySleep")
            // Lo que quedaba sigue igual: solo cambia la pantalla.
            if isAwake { startAwake(until: awakeUntil) }
        }
    }

    private(set) var isAwake = false
    /// Nulo si no hay límite.
    private(set) var awakeUntil: Date?
    /// Permiso de Accesibilidad, que macOS exige para cambiar clics y desplazamientos.
    private(set) var isTrusted = AXIsProcessTrusted()
    /// macOS dio el permiso pero no dejó escuchar los eventos.
    private(set) var hasFailed = false
    /// macOS no ha aceptado el atajo de cambiar de ventana.
    private(set) var switcherFailed = false
    /// Sin el permiso de grabar la pantalla no hay miniaturas.
    private(set) var seesWindows = CGPreflightScreenCaptureAccess()

    /// Para limpiar el teclado. No se recuerda: al abrir Brisa siempre funciona.
    private(set) var isKeyboardLocked = false
    /// Por qué no se ha podido bloquear. Es solo suyo: las demás utilidades siguen funcionando.
    enum KeyboardProblem { case needsPermission, failed }
    private(set) var keyboardProblem: KeyboardProblem?
    /// Una app protege lo que se escribe en ella y recibe las teclas igualmente.
    private(set) var keyboardGetsThrough = false

    /// Pulsar los dos botones del ratón sin moverlo.
    var buttonsMakeMiddleClick: Bool { middleClick && middleWithButtons }
    var needsPermission: Bool { (!options.isEmpty || windowSwitcher) && !isTrusted }
    private var options: InputTap.Options {
        .init(reversesMouse: reversesWheel && reversesMouse, reversesTrackpad: reversesWheel && reversesTrackpad,
              threeFingers: middleClick && middleWithFingers, buttonChord: buttonsMakeMiddleClick,
              buttonGestures: mouseGestures, edges: trackpadEdges ? edgeActions : nil,
              edgesVibrate: trackpadEdges && edgesVibrate)
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var tap: InputTap?
    @ObservationIgnored private let trackpad = Trackpad()
    /// Solo existe si hay bordes distintos en alguna app.
    @ObservationIgnored private var frontWatch: NSObjectProtocol?
    @ObservationIgnored private var tapOptions = InputTap.Options()
    /// Con un dedo en un borde, si ya se están eligiendo ventanas.
    @ObservationIgnored private var isPickingWindow = false
    @ObservationIgnored private let switcher = WindowSwitcher()
    @ObservationIgnored private let picker = EdgePicker()
    /// Por lado: verdadero es el izquierdo. Solo existen los que tienen algo.
    @ObservationIgnored private var edges: [Bool: EdgeNotes] = [:]
    @ObservationIgnored private lazy var notesKey = GlobalShortcut(.notes) { [weak self] in self.map { $0.edges[$0.notesOnLeft]?.summon() } }
    @ObservationIgnored private lazy var clipboardKey = GlobalShortcut(.clips) { [weak self] in self.map { $0.edges[$0.clipboardOnLeft]?.openClips() } }
    @ObservationIgnored private var awake: Awake?
    @ObservationIgnored private var keyboard: KeyboardLock?
    @ObservationIgnored private var keyboardWatch: NSObjectProtocol?
    @ObservationIgnored private var awakeEnd: Task<Void, Never>?

    private init() {
        let mouse = defaults.object(forKey: "reversesMouse") as? Bool ?? true, surface = defaults.bool(forKey: "reversesTrackpad")
        (reversesMouse, reversesTrackpad) = (mouse, surface)
        reversesWheel = defaults.bool(forKey: "reversesWheel") && (mouse || surface)
        let fingers = defaults.object(forKey: "middleWithFingers") as? Bool ?? true, buttons = defaults.bool(forKey: "middleWithButtons")
        (middleWithFingers, middleWithButtons) = (fingers, buttons)
        middleClick = defaults.bool(forKey: "middleClick") && (fingers || buttons)
        mouseGestures = defaults.bool(forKey: "mouseGestures")
        trackpadEdges = defaults.bool(forKey: "trackpadEdges")
        edgeActions = EdgeActions.load(from: defaults)
        edgesVibrate = defaults.object(forKey: "edgesVibrate") as? Bool ?? true
        let hasNotes = defaults.bool(forKey: "edgeNotes"), isLeft = defaults.bool(forKey: "notesOnLeft")
        (edgeNotes, notesOnLeft) = (hasNotes, isLeft)
        // Hasta la 2.5 el bolsillo era una opción de las notas: sigue como y donde estaba.
        if defaults.object(forKey: "pocket") == nil {
            defaults.set(hasNotes && defaults.object(forKey: "edgeShelf") as? Bool ?? true, forKey: "pocket")
            defaults.set(isLeft, forKey: "pocketOnLeft")
        }
        pocket = defaults.bool(forKey: "pocket")
        pocketOnLeft = defaults.bool(forKey: "pocketOnLeft")
        clipboard = defaults.bool(forKey: "clipboard")
        clipboardOnLeft = defaults.bool(forKey: "clipboardOnLeft")
        clipboardShortcut = SwitchShortcut(from: defaults, "clipboard")
        shelfForgets = defaults.bool(forKey: "shelfForgets")
        notesHideInFullScreen = defaults.bool(forKey: "notesHideInFullScreen")
        windowSwitcher = defaults.bool(forKey: "windowSwitcher")
        switcherShortcut = SwitchShortcut(from: defaults, "switcher") ?? .commandTab
        notesShortcut = SwitchShortcut(from: defaults, "notes")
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
        SystemSwitcher.recover()
        applySwitcher()
        if clipboard { ClipStore.shared.start() }
        applyEdges()
        applyShortcuts()
        Countdown.shared.finished = { CountdownAlert.shared.show(seconds: $0) }
        MenuBarIcons.shared.launch()
    }

    // MARK: Ratón y trackpad

    private func save(_ isOn: Bool, _ key: String) {
        defaults.set(isOn, forKey: key)
        if isOn && (!options.isEmpty || windowSwitcher) && !AXIsProcessTrusted() { requestPermission() }
        refreshPermission()
    }

    private func saveOption(_ isOn: Bool, _ key: String, of utility: ReferenceWritableKeyPath<Utilities, Bool>, other: Bool) {
        save(isOn, key)
        if !isOn && !other && self[keyPath: utility] { self[keyPath: utility] = false }
    }

    func requestPermission() {
        // La constante de Apple no se puede usar desde Swift 6; este es su valor.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func refreshPermission() {
        let new = AXIsProcessTrusted()
        if new != isTrusted { isTrusted = new }
        let sees = CGPreflightScreenCaptureAccess()
        if sees != seesWindows { seesWindows = sees }
        applyInput()
        applySwitcher()
        ClipStore.shared.refreshPermission()
        if !new && isKeyboardLocked { lockKeyboard(false) }
        // Con el permiso ya dado se puede volver a pulsar; bloquearlo, solo si se pide otra vez.
        if new && keyboardProblem == .needsPermission { keyboardProblem = nil }
    }

    private func applySwitcher() {
        let isWanted = windowSwitcher && isTrusted
        if isWanted && !isChoosingShortcut {
            let failed = !switcher.start(switcherShortcut)
            if failed { SystemSwitcher.recover() }
            if failed != switcherFailed { switcherFailed = failed }
        } else {
            switcher.stop()
            if isWanted { SystemSwitcher.setEnabled(false) } else { SystemSwitcher.recover() }
            if switcherFailed { switcherFailed = false }
        }
    }

    private func applyShortcuts() {
        let notesFail = !notesKey.set(edgeNotes && !isChoosingShortcut ? notesShortcut : nil)
        if notesFail != notesShortcutFailed { notesShortcutFailed = notesFail }
        let clipsFail = !clipboardKey.set(clipboard && !isChoosingShortcut ? clipboardShortcut : nil)
        if clipsFail != clipboardShortcutFailed { clipboardShortcutFailed = clipsFail }
    }

    // MARK: Bordes de la pantalla

    private func saveEdge(_ value: Bool, _ key: String) {
        defaults.set(value, forKey: key)
        applyEdges()
    }
    private func applyEdges() {
        func parts(_ onLeft: Bool) -> Set<EdgePart> {
            var parts: Set<EdgePart> = []
            if edgeNotes && notesOnLeft == onLeft { parts.insert(.notes) }
            if pocket && pocketOnLeft == onLeft { parts.insert(.shelf) }
            if clipboard && clipboardOnLeft == onLeft { parts.insert(.clips) }
            return parts
        }
        let wanted = [true: parts(true), false: parts(false)]
        // Primero se quita, para que al cambiar de lado las notas se guarden antes de volver a leerse.
        for onLeft in [!notesOnLeft, notesOnLeft] {
            guard let parts = wanted[onLeft] else { continue }
            if parts.isEmpty { edges.removeValue(forKey: onLeft)?.stop() } else {
                let edge = edges[onLeft] ?? EdgeNotes(isOnLeft: onLeft)
                edge.hidesInFullScreen = notesHideInFullScreen
                edges[onLeft] = edge
                edge.show(parts)
            }
        }
    }

    private func applyInput() {
        var wanted = isTrusted ? options : .init()
        wanted.pausedVideos = isTrusted
        guard wanted != tapOptions else { return }
        trackpad.stop()
        watchFront(nil)
        tap?.stop()
        tap = nil
        tapOptions = .init()
        // Un deslizamiento a medias ya no tendrá final.
        perform(.windowsEnd)
        perform(.pickEnd(isLifted: false))
        var failed = false
        if !wanted.isEmpty {
            let isReversed = wanted.reversesTrackpad
            let control = wanted.edges.map {
                EdgeControl($0, perform: { command in
                    // Llega con cada movimiento del dedo: directo, sin esperar a la interfaz.
                    if case .scroll(let points) = command { return Shortcuts.scroll(points) }
                    DispatchQueue.main.async { MainActor.assumeIsolated { Utilities.shared.perform(command) } }
                },
                            isNatural: { EdgeControl.isNatural(isReversed: isReversed) }, vibrate: wanted.edgesVibrate ? EdgeControl.vibration() : nil)
            }
            let new = InputTap(options: wanted, corners: wanted.usesCorners ? control?.corners : nil)
            if new.start() {
                tap = new
                tapOptions = wanted
                if wanted.threeFingers || wanted.edges != nil {
                    var touches: Trackpad.TouchHandler?, fingers: Trackpad.Handler?
                    if let control { touches = { control.touchesChanged($0) } }
                    if wanted.edges?.apps.isEmpty == false { watchFront(control) }
                    if wanted.threeFingers { fingers = { new.trackpadChanged(fingers: $0, center: $1) } }
                    failed = !trackpad.start(fingers, touches: touches)
                }
            } else { failed = true }
        }
        if failed != hasFailed { hasFailed = failed }
    }

    /// macOS avisa al cambiar de app: no hace falta ir mirando.
    private func watchFront(_ control: EdgeControl?) {
        let center = NSWorkspace.shared.notificationCenter
        if let frontWatch { center.removeObserver(frontWatch) }
        frontWatch = control.map { control in
            control.frontChanged(to: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
            return center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil) {
                control.frontChanged(to: ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier)
            }
        }
    }

    /// Lo que piden los bordes y las esquinas del trackpad.
    private func perform(_ command: EdgeControl.Command) {
        switch command {
        // Con el teclado bloqueado, nada debe escribirse.
        case .tabs, .undo, .cursor: if !isKeyboardLocked { type(command) }
        case .scroll(let points): Shortcuts.scroll(points)
        case .seek(let steps): MediaSeek.skip(seconds: Double(steps) * 5)
        case .desktop(let direction): DockSwipe.switchDesktop(direction)
        case .windows(let steps):
            switcher.slide(steps, isFirst: !isPickingWindow)
            isPickingWindow = true
        case .windowsEnd:
            guard isPickingWindow else { return }
            isPickingWindow = false
            switcher.endSlide()
        case .clips(let steps): picker.slide(.clips, steps)
        case .timer(let steps): picker.slide(.timer, steps)
        case .slipped: if isPickingWindow { switcher.takeBackStep() } else { picker.takeBackStep() }
        // Con el teclado bloqueado se copia, pero no se pega.
        case .pickEnd(let isLifted): picker.end(isLifted: isLifted, pastes: !isKeyboardLocked)
        case .lastWindow:
            switcher.slide(1, isFirst: true)
            switcher.endSlide()
        case .missionControl: NSWorkspace.shared.open(URL(filePath: "/System/Applications/Mission Control.app"))
        case .lockScreen:
            typealias Lock = @convention(c) () -> Int32
            let lock: Lock? = Spaces.symbol("SACLockScreenImmediate", in: "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login")
            if let lock { _ = lock() } else { NSSound.beep() }
        case .notes: if edgeNotes { edges[notesOnLeft]?.toggle() } else { NSSound.beep() }
        }
    }

    private func type(_ command: EdgeControl.Command) {
        switch command {
        case .tabs(let steps): Shortcuts.tab(steps)
        case .undo(let steps): Shortcuts.undo(steps)
        case .cursor(let steps, let byLines): Shortcuts.cursor(steps, byLines: byLines)
        default: break
        }
    }

    /// Al salir de Brisa: macOS lo retira todo, pero un gesto a medias hay que terminarlo antes.
    func stopAll() {
        trackpad.stop()
        tap?.stop(waits: true)
        tap = nil
        switcher.stop()
        picker.end(isLifted: false)
        Countdown.shared.stop()
        SystemSwitcher.recover()
        _ = notesKey.set(nil)
        _ = clipboardKey.set(nil)
        edges.values.forEach { $0.stop() }
        ClipStore.shared.stop()
        MenuBarIcons.shared.stop()
        lockKeyboard(false)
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

    // MARK: Bloquear el teclado

    func lockKeyboard(_ locks: Bool) {
        if keyboardProblem != nil { keyboardProblem = nil }
        guard locks != isKeyboardLocked else { return }
        if locks {
            // Sin permiso se pide y nada más: no debe bloquearse por sorpresa cuando se conceda.
            guard AXIsProcessTrusted() else {
                keyboardProblem = .needsPermission
                return requestPermission()
            }
            let new = KeyboardLock()
            guard new.start(ended: { [weak self] in self?.lockKeyboard(false) }) else {
                keyboardProblem = .failed
                return
            }
            keyboard = new
            keyboardWatch = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkKeyboard() }
            }
        } else {
            keyboard?.stop()
            keyboard = nil
            keyboardWatch.map(NSWorkspace.shared.notificationCenter.removeObserver)
            keyboardWatch = nil
        }
        isKeyboardLocked = locks
        checkKeyboard()
    }
    private func checkKeyboard() {
        let new = isKeyboardLocked && KeyboardLock.isBypassed
        if new != keyboardGetsThrough { keyboardGetsThrough = new }
    }

    // MARK: Mantener despierto

    func toggleAwake() { if isAwake { stopAwake() } else { startAwake() } }

    private func startAwake(until end: Date? = nil) {
        stopAwake()
        let seconds = end.map { max($0.timeIntervalSinceNow, 1) } ?? (duration == .forever ? nil : TimeInterval(duration.rawValue))
        guard let new = Awake(seconds: seconds, allowsDisplaySleep: allowsDisplaySleep) else { return }
        awake = new
        isAwake = true
        guard let seconds else { return }
        awakeUntil = end ?? .now.addingTimeInterval(seconds)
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

    var awakeStatus: String? {
        guard isAwake else { return nil }
        return awakeUntil.map { String(localized: "Hasta las \($0.formatted(date: .omitted, time: .shortened))") } ?? String(localized: "Hasta que lo apagues")
    }
}
