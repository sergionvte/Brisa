import AppKit
import Synchronization

/// Un dedo que se apoya justo en un borde del trackpad y se desliza por él. Cualquier otra cosa se descarta hasta
/// levantarlo: empezar más adentro, apartarse del borde, usar más dedos o estar escribiendo.
struct EdgeSlide {
    /// Los laterales se recorren de abajo arriba; el de arriba y el de abajo, de izquierda a derecha.
    enum Edge: String, CaseIterable, Sendable {
        case left, right, top, bottom
        fileprivate var isSide: Bool { self == .left || self == .right }
        fileprivate var limits: Limits { isSide ? EdgeSlide.sides : EdgeSlide.topAndBottom }
        /// Lo recorrido a lo largo del borde y lo que lo separa de él.
        fileprivate func along(_ touch: Touch) -> Double { isSide ? touch.y : touch.x }
        fileprivate func distance(_ touch: Touch) -> Double {
            switch self {
            case .left: touch.x
            case .right: 1 - touch.x
            case .bottom: touch.y
            case .top: 1 - touch.y
            }
        }
    }
    struct Touch: Equatable {
        var id: Int32
        /// De 0 a 1; el origen está abajo a la izquierda.
        var x, y: Double
    }
    enum Output: Equatable {
        case none
        /// Empieza a deslizar o sigue: el puntero debe quedarse quieto. `steps` es positivo hacia arriba o hacia la derecha.
        case slide(Edge, steps: Int)
        case end
    }

    /// Medidas de 0 a 1. El trackpad es más ancho que alto: los mismos milímetros son otra parte en cada sentido.
    fileprivate struct Limits {
        /// Unos 4 mm en un MacBook: el dedo queda medio fuera.
        var startWidth: Double
        var keepWidth: Double
        /// Unos 6 mm antes de reconocerlo, para que un roce no cuente.
        var threshold: Double
        /// Cuánto puede apartarse del borde: siempre un poco, y más cuanto más avanza.
        var drift, driftRatio: Double
    }
    fileprivate static let sides = Limits(startWidth: 0.03, keepWidth: 0.08, threshold: 0.07, drift: 0.02, driftRatio: 1 / 3)
    fileprivate static let topAndBottom = Limits(startWidth: 0.05, keepWidth: 0.13, threshold: 0.045, drift: 0.035, driftRatio: 0.85)
    /// Recorrido de cada paso: de un extremo al otro caben los 16 de macOS.
    static let step = 0.05

    private enum State {
        case idle, ignored
        /// Cerca de una esquina pueden ser dos: decide hacia dónde se mueve.
        case waiting([Edge], Touch)
        case sliding(Edge, id: Int32, from: Double)
    }
    private var state = State.idle
    private let edges: [Edge]

    init(edges: some Sequence<Edge> = [.left, .right]) { self.edges = Edge.allCases.filter(Set(edges).contains) }

    /// `canStart` solo se consulta cuando un dedo se apoya en el borde.
    mutating func update(_ touches: [Touch], canStart: () -> Bool) -> Output {
        guard let touch = touches.first else { return finish(.idle) }
        guard touches.count == 1 else { return finish(.ignored) }
        switch state {
        case .ignored: return .none
        case .idle:
            let near = edges.filter { $0.distance(touch) <= $0.limits.startWidth }
            state = !near.isEmpty && canStart() ? .waiting(near, touch) : .ignored
            return .none
        case .waiting(let near, let start):
            guard touch.id == start.id else { return finish(.ignored) }
            let left = near.filter { edge in
                let drift = abs(edge.distance(touch) - edge.distance(start)), advance = abs(edge.along(touch) - edge.along(start))
                return edge.distance(touch) <= edge.limits.keepWidth && drift <= max(edge.limits.drift, advance * edge.limits.driftRatio)
            }
            guard !left.isEmpty else { return finish(.ignored) }
            guard let edge = left.first(where: { abs($0.along(touch) - $0.along(start)) >= $0.limits.threshold }) else {
                state = .waiting(left, start)
                return .none
            }
            state = .sliding(edge, id: touch.id, from: edge.along(touch))
            return .slide(edge, steps: edge.along(touch) > edge.along(start) ? 1 : -1)
        case .sliding(let edge, let id, let from):
            guard touch.id == id, edge.distance(touch) <= edge.limits.keepWidth else { return finish(.ignored) }
            let steps = Int((edge.along(touch) - from) / Self.step)
            if steps != 0 { state = .sliding(edge, id: id, from: from + Double(steps) * Self.step) }
            return .slide(edge, steps: steps)
        }
    }

    private mutating func finish(_ next: State) -> Output {
        defer { state = next }
        if case .sliding = state { return .end }
        return .none
    }
}

/// Hace lo que se haya elegido para cada borde y cada esquina. El volumen, el brillo y la música son las mismas teclas que las del
/// teclado, así que macOS enseña su indicador y elige la salida de sonido, la pantalla y la app. Lo llama el hilo del trackpad.
final class EdgeControl: Sendable {
    /// Teclas especiales de macOS (`NX_KEYTYPE_…`).
    enum Key: Int { case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7, playPause = 16, next = 17, previous = 18 }
    /// Lo que no es una tecla. Los pasos son positivos hacia arriba o hacia la derecha.
    enum Command: Equatable, Sendable { case seek(Int), desktop(Int), windows(Int), windowsEnd, lastWindow, missionControl, lockScreen }

    private struct State {
        var slide: EdgeSlide
        var pointer = CGPoint.zero
        /// Lo que va una vez por gesto ya se ha hecho.
        var isSpent = false
        var picksWindow = false
    }
    private let state: Mutex<State>
    private let actions: EdgeActions
    let corners: CornerWatch
    private let canStart: @Sendable () -> Bool
    private let press: @Sendable (Key) -> Void
    private let perform: @Sendable (Command) -> Void
    /// Con `nil`, vuelve a soltarlo.
    private let hold: @Sendable (CGPoint?) -> Void
    enum Vibration { case step, end }
    /// Se nota en el dedo a cada paso; nulo si no se quiere.
    private let vibrate: (@Sendable (Vibration) -> Void)?

    init(_ actions: EdgeActions = .sides, canStart: @escaping @Sendable () -> Bool = EdgeControl.isFree, press: @escaping @Sendable (Key) -> Void = EdgeControl.post,
         perform: @escaping @Sendable (Command) -> Void = { _ in }, hold: @escaping @Sendable (CGPoint?) -> Void = EdgeControl.holdPointer,
         vibrate: (@Sendable (Vibration) -> Void)? = nil) {
        state = Mutex(State(slide: EdgeSlide(edges: actions.edges.keys)))
        corners = CornerWatch(active: Set(actions.corners.keys))
        (self.actions, self.canStart, self.press, self.perform, self.hold, self.vibrate) = (actions, canStart, press, perform, hold, vibrate)
    }

    func touchesChanged(_ touches: [EdgeSlide.Touch]) { touchesChanged(touches, at: CornerWatch.now) }

    func touchesChanged(_ touches: [EdgeSlide.Touch], at time: TimeInterval) {
        if !actions.corners.isEmpty, let corner = corners.update(touches, at: time, canStart: canStart), let action = actions.corners[corner] {
            tapped(action)
            vibrate?(.step)
            vibrate?(.end)
        }
        guard !actions.edges.isEmpty else { return }
        state.withLock { state in
            var pointer = state.pointer
            let output = state.slide.update(touches) {
                pointer = CGEvent(source: nil)?.location ?? .zero
                // Lo que empieza en una esquina en uso es un toque, no un deslizamiento.
                return !(touches.first.map(corners.contains) ?? false) && canStart()
            }
            state.pointer = pointer
            switch output {
            case .none: break
            case .end:
                hold(nil)
                if state.picksWindow { perform(.windowsEnd) }
                (state.isSpent, state.picksWindow) = (false, false)
                vibrate?(.end)
            case .slide(let edge, let steps):
                hold(pointer)
                // Una sola vibración aunque un deslizamiento rápido junte varios pasos.
                if steps != 0, let action = actions.edges[edge], slid(action, steps, &state) { vibrate?(.step) }
            }
        }
    }

    /// `false` si ya no quedaba nada que hacer en este gesto.
    private func slid(_ action: EdgeActions.Slide, _ steps: Int, _ state: inout State) -> Bool {
        func press(_ up: Key, _ down: Key, times: Int) { for _ in 0..<times { self.press(steps > 0 ? up : down) } }
        switch action {
        case .volume: press(.soundUp, .soundDown, times: abs(steps))
        case .brightness: press(.brightnessUp, .brightnessDown, times: abs(steps))
        case .seek: perform(.seek(steps))
        case .windows:
            state.picksWindow = true
            perform(.windows(steps))
        case .track, .desktop:
            guard !state.isSpent else { return false }
            state.isSpent = true
            if action == .track { press(.next, .previous, times: 1) } else { perform(.desktop(steps.signum())) }
        }
        return true
    }

    private func tapped(_ action: EdgeActions.Tap) {
        switch action {
        case .playPause: press(.playPause)
        case .next: press(.next)
        case .previous: press(.previous)
        case .mute: press(.mute)
        case .lastWindow: perform(.lastWindow)
        case .missionControl: perform(.missionControl)
        case .lockScreen: perform(.lockScreen)
        }
    }

    /// Ni escribiendo, que es cuando la palma roza el borde, ni con un botón pulsado. Solo mira cuánto hace de la última
    /// tecla; no sabe cuál fue.
    static func isFree() -> Bool {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) > 0.5
            && !CGEventSource.buttonState(.hidSystemState, button: .left)
    }

    /// Tras recolocar el puntero, macOS ignora el movimiento durante un cuarto de segundo: repetirlo lo deja quieto, y si
    /// algo se corta a medias se suelta solo.
    static func holdPointer(at point: CGPoint?) {
        if let point { CGWarpMouseCursorPosition(point) } else { CGAssociateMouseAndMouseCursorPosition(1) }
    }

    /// En los trackpads que no son Force Touch no pasa nada.
    static func vibration() -> @Sendable (Vibration) -> Void {
        let haptics = Haptics()
        return { $0 == .step ? haptics.step(on: Trackpad.touched) : haptics.end() }
    }

    static func post(_ key: Key) {
        DispatchQueue.main.async {
            for phase in [0xA, 0xB] {
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(phase << 8)), timestamp: 0, windowNumber: 0,
                                   context: nil, subtype: 8, data1: key.rawValue << 16 | phase << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
            }
        }
    }
}
