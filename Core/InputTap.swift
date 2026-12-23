import AppKit

/// Reconoce un toque con tres dedos: bajan, casi no se mueven y suben enseguida.
struct ThreeFingerTap {
    static let maximumDuration = 0.3
    /// En proporción del trackpad.
    static let maximumDrift = 0.04

    private var began: TimeInterval?
    private var anchor: CGPoint?
    private var isValid = false

    /// Devuelve `true` al levantar los dedos si ha sido un toque.
    mutating func update(_ touches: [CGPoint], at time: TimeInterval) -> Bool {
        if touches.isEmpty {
            defer { self = ThreeFingerTap() }
            return isValid && anchor != nil && time - (began ?? time) <= Self.maximumDuration
        }
        if began == nil {
            began = time
            isValid = true
        }
        if touches.count > 3 { isValid = false }
        if touches.count == 3 {
            let center = CGPoint(x: touches.reduce(0) { $0 + $1.x } / 3, y: touches.reduce(0) { $0 + $1.y } / 3)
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
        var reversesWheel = false
        var middleClick = false
        var isEmpty: Bool { !reversesWheel && !middleClick }
    }

    /// `NSEvent.EventType.gesture`, que CGEventType no nombra.
    private static let gesture = UInt32(NSEvent.EventType.gesture.rawValue)
    /// Pasado este tiempo sin noticias del trackpad, el clic viene de un ratón.
    static let touchLifetime = 1.0

    private let options: Options
    private var port: CFMachPort?
    // Solo los usa el hilo del tap.
    private var fingers = 0
    private var lastTouch: TimeInterval = 0
    private var tap = ThreeFingerTap()
    private var isConverting = false

    init(options: Options) { self.options = options }

    /// `false` si macOS no lo permite.
    func start() -> Bool {
        var types: [UInt32] = []
        if options.reversesWheel { types.append(CGEventType.scrollWheel.rawValue) }
        if options.middleClick {
            types += [CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDragged].map(\.rawValue) + [Self.gesture]
        }
        guard !types.isEmpty, let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: types.reduce(0) { $0 | CGEventMask(1) << CGEventMask($1) },
            callback: { _, type, event, info in
                if let info { Unmanaged<InputTap>.fromOpaque(info).takeUnretainedValue().handle(type, event) }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.port = port
        // El hilo retiene `self`; al invalidar el puerto su bucle se queda sin fuentes y termina.
        let thread = Thread { [self] in
            guard let port = self.port, let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CFRunLoopRun()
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

    func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let port, CFMachPortIsValid(port) { CGEvent.tapEnable(tap: port, enable: true) }
        case .scrollWheel: Self.reverseIfWheel(event)
        case .leftMouseDown:
            isConverting = fingers == 3 && ProcessInfo.processInfo.systemUptime - lastTouch < Self.touchLifetime
            if isConverting {
                tap.cancel()
                Self.makeMiddle(event, .otherMouseDown)
            }
        case .leftMouseDragged where isConverting: Self.makeMiddle(event, .otherMouseDragged)
        case .leftMouseUp where isConverting:
            isConverting = false
            Self.makeMiddle(event, .otherMouseUp)
        default:
            guard type.rawValue == Self.gesture, let event = NSEvent(cgEvent: event) else { return }
            let touches = event.touches(matching: .touching, in: nil).map(\.normalizedPosition)
            if touchesChanged(touches, at: ProcessInfo.processInfo.systemUptime) { Self.postMiddleClick() }
        }
    }

    /// Devuelve `true` si acaba de completarse un toque con tres dedos.
    func touchesChanged(_ touches: [CGPoint], at time: TimeInterval) -> Bool {
        fingers = touches.count
        lastTouch = time
        return tap.update(touches, at: time)
    }

    /// Los gestos del trackpad y del Magic Mouse tienen fases; las ruedas no, aunque su controlador suavice el movimiento.
    static func reverseIfWheel(_ event: CGEvent) {
        guard event.getIntegerValueField(.scrollWheelEventScrollPhase) == 0,
              event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else { return }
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

    private static func postMiddleClick() {
        guard let position = CGEvent(source: nil)?.location else { return }
        for type in [CGEventType.otherMouseDown, .otherMouseUp] {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: position, mouseButton: .center)?.post(tap: .cghidEventTap)
        }
    }
}
