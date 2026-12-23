import AppKit
import Synchronization

/// Reconoce un toque con tres dedos: bajan, casi no se mueven y suben enseguida.
struct ThreeFingerTap {
    static let maximumDuration = 0.3
    /// En proporción del trackpad.
    static let maximumDrift = 0.04

    private var began: TimeInterval?
    private var anchor: CGPoint?
    private var isValid = false

    /// Devuelve `true` al levantar los dedos si ha sido un toque. `center` solo cuenta con tres dedos.
    mutating func update(fingers: Int, center: CGPoint, at time: TimeInterval) -> Bool {
        if fingers == 0 {
            defer { self = ThreeFingerTap() }
            return isValid && anchor != nil && time - (began ?? time) <= Self.maximumDuration
        }
        if began == nil {
            began = time
            isValid = true
        }
        if fingers > 3 { isValid = false }
        if fingers == 3 {
            if let anchor { if hypot(center.x - anchor.x, center.y - anchor.y) > Self.maximumDrift { isValid = false } } else { anchor = center }
        }
        return false
    }

    /// Si además se pulsó, ya se convirtió en clic central y el toque no cuenta.
    mutating func cancel() { isValid = false }
}

/// Escucha los eventos justos y los modifica al vuelo. Tiene su propio hilo para que una app ocupada no frene
/// el cursor, y ese hilo duerme mientras no llega nada. Necesita el permiso de Accesibilidad.
final class InputTap: @unchecked Sendable {
    struct Options: Equatable, Sendable {
        var reversesMouse = false
        var reversesTrackpad = false
        var reversesAny: Bool { reversesMouse || reversesTrackpad }
        /// Clic central tocando o pulsando con tres dedos.
        var threeFingers = false
        /// Clic central con los botones izquierdo y derecho a la vez, solo con ratón.
        var buttonChord = false
        /// Con esos mismos botones, gestos de escritorio al mover el ratón y clic central al soltar sin moverlo.
        var buttonGestures = false
        var usesButtons: Bool { buttonChord || buttonGestures }
        var isEmpty: Bool { !reversesAny && !threeFingers && !usesButtons }
    }

    /// Marca los clics que Brisa retuvo y vuelve a entregar, para no retenerlos otra vez.
    static let replayed: Int64 = 0x42726973

    private let options: Options
    private var port: CFMachPort?
    /// Lo escribe el hilo del trackpad y lo lee el de los clics.
    private let touch = Mutex((fingers: 0, tap: ThreeFingerTap()))
    // Solo los usa el hilo del tap.
    private var isConverting = false
    private var chord = ButtonChord()
    /// Solo existe con los dos botones pulsados y los gestos encendidos.
    private(set) var gesture: MouseGesture?
    private var held: CGEvent?
    private var timer: CFRunLoopTimer?

    init(options: Options) { self.options = options }

    /// `false` si macOS no lo permite.
    func start() -> Bool {
        var types: [UInt32] = []
        if options.reversesAny { types.append(CGEventType.scrollWheel.rawValue) }
        if options.threeFingers || options.usesButtons { types += [CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDragged].map(\.rawValue) }
        if options.usesButtons { types += [CGEventType.rightMouseDown, .rightMouseUp, .rightMouseDragged].map(\.rawValue) }
        guard !types.isEmpty, let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: types.reduce(0) { $0 | CGEventMask(1) << CGEventMask($1) },
            callback: { proxy, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let result = Unmanaged<InputTap>.fromOpaque(info).takeUnretainedValue().handle(type, event)
                // macOS entrega lo que se publica aquí antes que el evento devuelto.
                result.first?.tapPostEvent(proxy)
                return result.deliversCurrent ? Unmanaged.passUnretained(event) : nil
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.port = port
        // El hilo retiene `self`; al invalidar el puerto su bucle se queda sin fuentes y termina.
        let thread = Thread { [self] in
            guard let port = self.port, let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CFRunLoopRun()
            // Al apagarlo a medias, que no se quede nada pulsado.
            release()
        }
        thread.name = "Brisa: ratón y trackpad"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    func stop() {
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
    }

    struct Result {
        /// Un clic retenido que debe llegar antes que el actual.
        var first: CGEvent?
        var deliversCurrent = true
    }

    @discardableResult func handle(_ type: CGEventType, _ event: CGEvent) -> Result {
        if event.getIntegerValueField(.eventSourceUserData) == Self.replayed { return Result() }
        if convertWithFingers(type, event) { return Result() }
        guard options.usesButtons, !Self.isTrackpadClick(event) else { return Result() }
        let input: ButtonChord.Input? = switch type {
        case .leftMouseDown: .down(.left)
        case .leftMouseUp: .up(.left)
        case .leftMouseDragged: .dragged(.left)
        case .rightMouseDown: .down(.right)
        case .rightMouseUp: .up(.right)
        case .rightMouseDragged: .dragged(.right)
        default: nil
        }
        guard let input else { return Result() }
        switch chord.handle(input) {
        case .pass: return Result()
        case .hold:
            held = event.copy()
            startTimer()
            return Result(deliversCurrent: false)
        case .releaseHeldThenPass: return Result(first: takeHeld())
        case .middleDown:
            _ = takeHeld()
            if options.buttonGestures {
                gesture = MouseGesture()
                return Result(deliversCurrent: false)
            }
            Self.makeMiddle(event, .otherMouseDown)
        case .middleDragged:
            if gesture != nil {
                let events = gesture?.move(dx: event.getDoubleValueField(.mouseEventDeltaX), dy: event.getDoubleValueField(.mouseEventDeltaY), at: Self.now)
                events?.forEach { $0.post(tap: .cgSessionEventTap) }
                event.type = .mouseMoved
            } else { Self.makeMiddle(event, .otherMouseDragged) }
        case .middleUp:
            if gesture != nil {
                endGesture()
                return Result(deliversCurrent: false)
            }
            Self.makeMiddle(event, .otherMouseUp)
        case .move: event.type = .mouseMoved
        case .swallow: return Result(deliversCurrent: false)
        }
        return Result()
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func endGesture() {
        guard let ended = gesture else { return }
        gesture = nil
        switch ended.end(at: Self.now) {
        case .tap: Self.postMiddle([.otherMouseDown, .otherMouseUp])
        case .swipe(let events): events.forEach { $0.post(tap: .cgSessionEventTap) }
        }
    }

    /// Termina lo que esté a medias: un deslizamiento sin final dejaría el escritorio a medio camino.
    private func release() {
        guard chord.isMiddleDown else { return }
        if gesture?.axis != nil { endGesture() } else if gesture == nil { Self.postMiddle([.otherMouseUp]) }
        gesture = nil
        chord = ButtonChord()
    }

    /// macOS marca así los clics que vienen de una superficie táctil.
    static func isTrackpadClick(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.mouseEventSubtype) == Int64(NSEvent.EventSubtype.touch.rawValue)
    }

    private func takeHeld() -> CGEvent? {
        defer { held = nil }
        if let timer { CFRunLoopTimerInvalidate(timer) }
        timer = nil
        return held
    }

    /// Un único aviso por clic, solo mientras hay un botón retenido.
    private func startTimer() {
        let new = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + ButtonChord.window, 0, 0, 0) { [weak self] _ in
            guard let self, chord.expire(), let event = takeHeld() else { return }
            event.setIntegerValueField(.eventSourceUserData, value: Self.replayed)
            event.post(tap: .cgSessionEventTap)
        }
        timer = new
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), new, .commonModes)
    }

    /// `true` si el evento ya está resuelto y no debe pasar por el gesto de dos botones.
    private func convertWithFingers(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            release()
            if let port, CFMachPortIsValid(port) { CGEvent.tapEnable(tap: port, enable: true) }
        case .scrollWheel: if Self.isTrackpad(event) ? options.reversesTrackpad : options.reversesMouse { Self.reverse(event) }
        case .leftMouseDown:
            isConverting = options.threeFingers && Self.isTrackpadClick(event) && touch.withLock {
                guard $0.fingers == 3 else { return false }
                $0.tap.cancel()
                return true
            }
            if isConverting {
                Self.makeMiddle(event, .otherMouseDown)
            }
            return isConverting
        case .leftMouseDragged where isConverting: Self.makeMiddle(event, .otherMouseDragged)
        case .leftMouseUp where isConverting:
            isConverting = false
            Self.makeMiddle(event, .otherMouseUp)
        default:
            return false
        }
        return true
    }

    /// Desde el trackpad, con cada cambio.
    func trackpadChanged(fingers: Int, center: CGPoint) {
        if touchesChanged(fingers: fingers, center: center, at: ProcessInfo.processInfo.systemUptime) { Self.postMiddle([.otherMouseDown, .otherMouseUp]) }
    }

    /// Devuelve `true` si acaba de completarse un toque con tres dedos.
    func touchesChanged(fingers: Int, center: CGPoint, at time: TimeInterval) -> Bool {
        touch.withLock {
            $0.fingers = fingers
            return $0.tap.update(fingers: fingers, center: center, at: time)
        }
    }

    /// Los gestos del trackpad y del Magic Mouse tienen fases; las ruedas no, aunque su controlador suavice el movimiento.
    /// La inercia, al levantar los dedos, también cuenta como trackpad.
    static func isTrackpad(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.scrollWheelEventScrollPhase) != 0 || event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0
    }

    private static func reverse(_ event: CGEvent) {
        let whole: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2]
        let points: [CGEventField] = [.scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2]
        let fixed: [CGEventField] = [.scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2]
        // Primero se lee todo: al escribir las líneas, macOS recalcula el resto.
        let integers = (whole + points).map { ($0, event.getIntegerValueField($0)) }
        let doubles = fixed.map { ($0, event.getDoubleValueField($0)) }
        for (field, value) in integers { event.setIntegerValueField(field, value: -value) }
        for (field, value) in doubles { event.setDoubleValueField(field, value: -value) }
    }

    private static func makeMiddle(_ event: CGEvent, _ type: CGEventType) {
        event.type = type
        event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(CGMouseButton.center.rawValue))
    }

    private static func postMiddle(_ types: [CGEventType]) {
        guard let position = CGEvent(source: nil)?.location else { return }
        for type in types {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: position, mouseButton: .center)?.post(tap: .cghidEventTap)
        }
    }
}
