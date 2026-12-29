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
        /// Con esos mismos botones, gestos de escritorio al mover el ratón. Sin moverlo solo cuenta `buttonChord`.
        var buttonGestures = false
        /// Que un clic reanude un vídeo en pausa a pantalla completa en Safari. No es una opción: va siempre que hay permiso.
        var pausedVideos = false
        /// Los bordes y las esquinas del trackpad, que atiende `EdgeControl`. Aquí solo se descartan los clics de tocar una esquina.
        var edges: EdgeActions?
        var usesCorners: Bool { edges?.corners.isEmpty == false }
        /// Una vibración corta a cada paso de los bordes.
        var edgesVibrate = false
        var usesButtons: Bool { buttonChord || buttonGestures }
        var isEmpty: Bool { !reversesAny && !threeFingers && !usesButtons && !pausedVideos && edges == nil }
    }

    private let options: Options
    private var port: CFMachPort?
    /// El bucle del hilo; se escribe antes de avisar con `ready`.
    private var loop: CFRunLoop?
    private let ready = DispatchSemaphore(value: 0)
    /// Lo escribe el hilo del trackpad y lo lee el de los clics.
    private let touch = Mutex((fingers: 0, tap: ThreeFingerTap()))
    // Solo los usa el hilo del tap.
    private var isConverting = false
    private var chord = ButtonChord()
    /// Solo existe con los dos botones pulsados y los gestos encendidos.
    private(set) var gesture: MouseGesture?
    private let finished = DispatchSemaphore(value: 0)
    private let post: (CGEvent) -> Void
    private let joins: (ButtonChord.Button) -> Bool

    /// Si hay una capa sobre el vídeo donde se acaba de pulsar.
    private var question: PausedVideo.Question?
    private let covers: @Sendable (CGPoint) -> Bool
    private let click: () -> Void
    private let corners: CornerWatch?
    /// Con el clic de una esquina ya descartado, falta descartar que se suelta.
    private var ignoredClick: CGEventType?

    init(options: Options, corners: CornerWatch? = nil, joins: @escaping (ButtonChord.Button) -> Bool = InputTap.waits(for:),
         post: @escaping (CGEvent) -> Void = { $0.post(tap: .cgSessionEventTap) },
         click: @escaping () -> Void = { InputTap.postMiddle([.otherMouseDown, .otherMouseUp]) },
         covers: @escaping @Sendable (CGPoint) -> Bool = { PausedVideo.isCovered(at: $0) }) {
        self.corners = corners
        self.covers = covers
        self.options = options
        self.click = click
        self.joins = joins
        self.post = post
    }

    /// `false` si macOS no lo permite.
    func start() -> Bool {
        var types: [UInt32] = []
        if options.reversesAny { types.append(CGEventType.scrollWheel.rawValue) }
        if options.threeFingers || options.usesButtons || options.pausedVideos || options.usesCorners { types += [CGEventType.leftMouseDown, .leftMouseUp].map(\.rawValue) }
        if options.threeFingers || options.usesButtons || options.usesCorners { types.append(CGEventType.leftMouseDragged.rawValue) }
        if options.usesButtons || options.usesCorners { types += [CGEventType.rightMouseDown, .rightMouseUp, .rightMouseDragged].map(\.rawValue) }
        guard !types.isEmpty, let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: types.reduce(0) { $0 | CGEventMask(1) << CGEventMask($1) },
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let delivers = Unmanaged<InputTap>.fromOpaque(info).takeUnretainedValue().handle(type, event)
                return delivers ? Unmanaged.passUnretained(event) : nil
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.port = port
        // El hilo retiene `self` hasta que `stop` le pide terminar.
        let thread = Thread { [self] in
            guard let port = self.port, let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
                ready.signal()
                return
            }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            loop = CFRunLoopGetCurrent()
            ready.signal()
            CFRunLoopRun()
            // Al apagarlo a medias, que no se quede nada pulsado.
            release()
            finished.signal()
        }
        thread.name = "Brisa: ratón y trackpad"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return true
    }

    /// Con `waits`, no vuelve hasta soltar lo que estuviera a medias; hace falta si la app se va a cerrar.
    func stop(waits: Bool = false) {
        guard let port, let loop else { return }
        self.loop = nil
        CGEvent.tapEnable(tap: port, enable: false)
        // Lo cierra su propio hilo: si se invalida desde otro, a veces no se entera y se queda dormido para siempre.
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) {
            CFMachPortInvalidate(port)
            CFRunLoopStop(CFRunLoopGetCurrent())
        }
        CFRunLoopWakeUp(loop)
        if waits { _ = finished.wait(timeout: .now() + 0.3) }
    }

    /// Devuelve `false` si el evento no debe llegar a nadie.
    @discardableResult func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if let delivers = handleCorner(type, event) { return delivers }
        if options.pausedVideos && type == .leftMouseDown { question = PausedVideo.Question(event.location, covers: covers) }
        let delivers = convert(type, event)
        // Solo cuenta un clic que sigue siendo izquierdo.
        if question != nil && !(delivers && event.type == type) { question = nil }
        if type == .leftMouseUp, let asked = question {
            question = nil
            if asked.isCovered() {
                event.location = PausedVideo.release(pressed: asked.point, released: event.location, screen: PausedVideo.screen(at: asked.point))
            }
        }
        return delivers
    }

    /// Nulo si no es un clic de una esquina.
    private func handleCorner(_ type: CGEventType, _ event: CGEvent) -> Bool? {
        switch type {
        case .leftMouseDown, .rightMouseDown:
            ignoredClick = nil
            guard let corners, Self.isTrackpadClick(event), corners.takesClick() else { return nil }
            ignoredClick = type
            return false
        case .leftMouseDragged where ignoredClick == .leftMouseDown, .rightMouseDragged where ignoredClick == .rightMouseDown:
            event.type = .mouseMoved
            return true
        case .leftMouseUp where ignoredClick == .leftMouseDown, .rightMouseUp where ignoredClick == .rightMouseDown:
            ignoredClick = nil
            return false
        default: return nil
        }
    }

    private func convert(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if convertWithFingers(type, event) { return true }
        guard options.usesButtons, !Self.isTrackpadClick(event) else { return true }
        let input: ButtonChord.Input? = switch type {
        case .leftMouseDown: .down(.left)
        case .leftMouseUp: .up(.left)
        case .leftMouseDragged: .dragged(.left)
        case .rightMouseDown: .down(.right)
        case .rightMouseUp: .up(.right)
        case .rightMouseDragged: .dragged(.right)
        default: nil
        }
        guard let input else { return true }
        switch chord.handle(input, joins: joins) {
        case .pass: break
        case .middleDown:
            if options.buttonGestures {
                gesture = MouseGesture(desktop: Spaces.span())
                return false
            }
            Self.makeMiddle(event, .otherMouseDown)
        case .middleDragged:
            if gesture != nil {
                let events = gesture?.move(dx: event.getDoubleValueField(.mouseEventDeltaX), dy: event.getDoubleValueField(.mouseEventDeltaY), at: Self.now)
                events?.forEach(post)
                event.type = .mouseMoved
            } else { Self.makeMiddle(event, .otherMouseDragged) }
        case .middleUp:
            if gesture != nil {
                endGesture()
                return false
            }
            Self.makeMiddle(event, .otherMouseUp)
        case .move: event.type = .mouseMoved
        case .swallow: return false
        }
        return true
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func endGesture() {
        guard let ended = gesture else { return }
        gesture = nil
        switch ended.end(at: Self.now) {
        case .tap: if options.buttonChord { click() }
        case .swipe(let events): events.forEach(post)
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

    /// Espera al otro botón sin soltar el evento. Nunca se guarda una copia para entregarla después: macOS no la reconoce
    /// como el clic del ratón y sigue arrastrando la ventana anterior. Si se suelta o se mueve antes, no hay más que esperar.
    static func waits(for button: ButtonChord.Button) -> Bool {
        func isDown(_ button: ButtonChord.Button) -> Bool { CGEventSource.buttonState(.hidSystemState, button: button == .left ? .left : .right) }
        func position() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
        let start = position(), end = now + ButtonChord.window
        while !isDown(button) {
            let here = position()
            guard now < end, isDown(button.other), hypot(here.x - start.x, here.y - start.y) < ButtonChord.slop else { return false }
            usleep(2000)
        }
        return true
    }

    /// `true` si el evento ya está resuelto y no debe pasar por el gesto de dos botones.
    private func convertWithFingers(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            release()
            if let port, CFMachPortIsValid(port) { CGEvent.tapEnable(tap: port, enable: true) }
        // Lo que desplaza Brisa desde un borde ya va en su sentido.
        case .scrollWheel where event.getIntegerValueField(.eventSourceUserData) == Shortcuts.mark: break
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

    static func postMiddle(_ types: [CGEventType]) {
        guard let position = CGEvent(source: nil)?.location else { return }
        for type in types {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: position, mouseButton: .center)?.post(tap: .cghidEventTap)
        }
    }
}
