import AppKit
import Synchronization

/// Un dedo que se apoya justo en un borde del trackpad y se desliza por él. Cualquier otra cosa se descarta hasta
/// levantarlo: empezar más adentro, apartarse del borde, usar más dedos o estar escribiendo.
struct EdgeSlide {
    /// Los laterales se recorren de abajo arriba; el de arriba y el de abajo, de izquierda a derecha.
    enum Edge: String, CaseIterable, Sendable {
        case left, right, top, bottom
        var isSide: Bool { self == .left || self == .right }
        fileprivate var limits: Limits { isSide ? EdgeSlide.sides : EdgeSlide.topAndBottom }
        /// Si el dedo se apoya justo en el borde.
        func touches(_ touch: Touch) -> Bool { distance(touch) <= limits.startWidth }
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
        /// Ya deslizando se perdona más: el dedo gira alrededor de la mano, y se cortaba a medias.
        var slideWidth: Double
        /// Unos 6 mm antes de reconocerlo, para que un roce no cuente.
        var threshold: Double
        /// Cuánto puede apartarse del borde: siempre un poco, y más cuanto más avanza.
        var drift, driftRatio: Double
    }
    fileprivate static let sides = Limits(startWidth: 0.03, keepWidth: 0.08, slideWidth: 0.12, threshold: 0.07, drift: 0.02, driftRatio: 1 / 3)
    fileprivate static let topAndBottom = Limits(startWidth: 0.05, keepWidth: 0.13, slideWidth: 0.19, threshold: 0.045, drift: 0.035, driftRatio: 0.85)
    /// Recorrido de cada paso: de un extremo al otro caben los 16 de macOS.
    static let step = 0.05

    private enum State {
        case idle, ignored
        /// Cerca de una esquina pueden ser dos: decide hacia dónde se mueve.
        case waiting([Edge], Touch)
        case sliding(Edge, id: Int32, from: Double)
    }
    private var state = State.idle
    private let edges: [Edge], steps: [Edge: Double]
    /// Lo recorrido en el último movimiento, sin esperar a completar un paso.
    private(set) var advance = 0.0
    /// Si lo último acabó al levantar el dedo, y no por apartarse o apoyar otro.
    private(set) var isLifted = false
    private var last = 0.0

    /// `steps` cambia lo que mide el paso en algún borde.
    init(edges: some Sequence<Edge> = [.left, .right], steps: [Edge: Double] = [:]) { (self.edges, self.steps) = (Edge.allCases.filter(Set(edges).contains), steps) }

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
            (advance, last) = (edge.along(touch) - edge.along(start), edge.along(touch))
            return .slide(edge, steps: edge.along(touch) > edge.along(start) ? 1 : -1)
        case .sliding(let edge, let id, let from):
            guard touch.id == id, edge.distance(touch) <= edge.limits.slideWidth else { return finish(.ignored) }
            (advance, last) = (edge.along(touch) - last, edge.along(touch))
            let step = self.steps[edge] ?? Self.step, steps = Int((edge.along(touch) - from) / step)
            if steps != 0 { state = .sliding(edge, id: id, from: from + Double(steps) * step) }
            return .slide(edge, steps: steps)
        }
    }

    private mutating func finish(_ next: State) -> Output {
        defer { state = next }
        if case .sliding = state {
            if case .idle = next { isLifted = true } else { isLifted = false }
            return .end
        }
        return .none
    }
}

/// Al levantar el dedo casi siempre rueda un poco, y a veces cambiaba lo que se llevaba un rato mirando. Un paso en el último instante
/// no cuenta si antes el dedo estaba quieto; deslizando rápido, sí.
struct LiftSlip: Equatable {
    /// Menos de lo que se tarda en ver algo y decidir levantar el dedo.
    static let instant = 0.08, rest = 0.25
    private var last: TimeInterval?, before: TimeInterval?

    mutating func stepped(at time: TimeInterval) { (before, last) = (last, time) }
    func happened(liftingAt time: TimeInterval) -> Bool {
        guard let last, let before else { return false }
        return time - last < Self.instant && last - before >= Self.rest
    }
}

/// Hace lo que se haya elegido para cada borde y cada esquina. El volumen, el brillo y la música son las mismas teclas que las del
/// teclado, así que macOS enseña su indicador y elige la salida de sonido, la pantalla y la app. Lo llama el hilo del trackpad.
final class EdgeControl: Sendable {
    /// Teclas especiales de macOS (`NX_KEYTYPE_…`).
    enum Key: Int { case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7, playPause = 16, next = 17, previous = 18, lightUp = 21, lightDown = 22 }
    /// Lo que no es una tecla. Los pasos son positivos hacia arriba o hacia la derecha.
    enum Command: Equatable, Sendable {
        case seek(Int), desktop(Int), windows(Int), windowsEnd, lastWindow, missionControl, lockScreen, notes
        case tabs(Int), undo(Int), cursor(Int, byLines: Bool)
        case clips(Int), timer(Int), pickEnd(isLifted: Bool)
        /// El último paso fue sin querer: se vuelve a lo de antes. Llega justo antes de terminar.
        case slipped
        /// En puntos; positivo sube.
        case scroll(Int)
    }

    private struct State {
        /// Lo de la app que estaba delante al empezar el gesto: no cambia a mitad.
        var actions: EdgeActions
        var slide: EdgeSlide
        var flick: InwardFlick
        var isTouching = false
        /// Lo de la app que ha pasado delante, hasta el gesto siguiente.
        var next: EdgeActions?
        var pointer = CGPoint.zero
        /// Dónde estaba al apoyar el dedo que puede ir hacia dentro.
        var flickStart = CGPoint.zero
        var heldAt = -TimeInterval.infinity
        enum Cover { case ready, on, spent }
        var cover = Cover.ready
        /// Lo que va una vez por gesto ya se ha hecho.
        var isSpent = false
        var picksWindow = false
        /// Algo que se hace al levantar el dedo, y solo entonces.
        var picks = false
        var slip = LiftSlip()
        /// Lo que queda por desplazar y no llega a un punto.
        var scrollRest = 0.0
    }
    private let state: Mutex<State>
    private let all: EdgeActions
    let corners: CornerWatch
    private let canStart: @Sendable () -> Bool
    private let pointer: @Sendable () -> CGPoint
    private let press: @Sendable (Key) -> Void
    /// Un cuarto de paso, mientras se pulsa ⌥.
    private let pressFine: @Sendable (Key) -> Void
    private let isFine: @Sendable () -> Bool
    private let perform: @Sendable (Command) -> Void
    private let isNatural: @Sendable () -> Bool
    /// Con `nil`, vuelve a soltarlo.
    private let hold: @Sendable (CGPoint?) -> Void
    /// Esconde el puntero o lo vuelve a enseñar.
    private let cover: @Sendable (Bool) -> Void
    enum Vibration { case step, end }
    /// Se nota en el dedo a cada paso; nulo si no se quiere.
    private let vibrate: (@Sendable (Vibration) -> Void)?

    init(_ actions: EdgeActions = .sides, canStart: @escaping @Sendable () -> Bool = EdgeControl.isFree, press: @escaping @Sendable (Key) -> Void = { EdgeControl.post($0) },
         pressFine: @escaping @Sendable (Key) -> Void = { EdgeControl.post($0, isFine: true) }, isFine: @escaping @Sendable () -> Bool = EdgeControl.isOptionDown,
         perform: @escaping @Sendable (Command) -> Void = { _ in }, hold: @escaping @Sendable (CGPoint?) -> Void = EdgeControl.holdPointer,
         isNatural: @escaping @Sendable () -> Bool = { EdgeControl.isNatural() }, pointer: @escaping @Sendable () -> CGPoint = { CGEvent(source: nil)?.location ?? .zero },
         cover: @escaping @Sendable (Bool) -> Void = PointerCover.set, vibrate: (@Sendable (Vibration) -> Void)? = nil) {
        let first = actions.resolved(for: nil)
        state = Mutex(State(actions: first, slide: EdgeSlide(edges: first.edges.keys, steps: first.steps), flick: InwardFlick(edges: actions.flicks.keys)))
        corners = CornerWatch(active: Set(first.corners.keys))
        (self.pressFine, self.isFine, self.isNatural, self.pointer, self.cover) = (pressFine, isFine, isNatural, pointer, cover)
        (self.all, self.canStart, self.press, self.perform, self.hold, self.vibrate) = (actions, canStart, press, perform, hold, vibrate)
    }

    /// La app que está delante.
    func frontChanged(to app: String?) {
        let actions = all.resolved(for: app)
        state.withLock { $0.next = actions == $0.actions ? nil : actions }
    }

    /// Con el primer dedo se decide qué toca hasta levantarlos todos.
    private func begin(_ touches: [EdgeSlide.Touch]) -> EdgeActions {
        state.withLock { state in
            if !state.isTouching, !touches.isEmpty, let next = state.next {
                (state.actions, state.next, state.slide) = (next, nil, EdgeSlide(edges: next.edges.keys, steps: next.steps))
                corners.activate(Set(next.corners.keys))
            }
            state.isTouching = !touches.isEmpty
            return state.actions
        }
    }

    func touchesChanged(_ touches: [EdgeSlide.Touch]) { touchesChanged(touches, at: CornerWatch.now) }

    func touchesChanged(_ touches: [EdgeSlide.Touch], at time: TimeInterval) {
        let actions = begin(touches)
        // Se pregunta como mucho una vez al apoyar el dedo, aunque interese a los tres gestos.
        var free: Bool?
        func isFree() -> Bool {
            if free == nil { free = canStart() }
            return free!
        }
        if !actions.corners.isEmpty, let corner = corners.update(touches, at: time, canStart: isFree), let action = actions.corners[corner] {
            tapped(action)
            vibrate?(.step)
            vibrate?(.end)
        }
        if !actions.flicks.isEmpty, let (edge, start) = state.withLock({ state -> (EdgeSlide.Edge, CGPoint)? in
            var start = state.flickStart
            let edge = state.flick.update(touches, at: time) {
                start = pointer()
                return !(touches.first.map(corners.contains) ?? false) && isFree()
            }
            state.flickStart = start
            // Una vez por gesto: que no parpadee. Si no era, reaparece donde lo haya llevado el dedo.
            if touches.isEmpty {
                if state.cover == .on, edge == nil { cover(false) }
                state.cover = .ready
            }
            else if state.cover == .ready, state.flick.isLikely { state.cover = .on; cover(true) }
            else if state.cover == .on, !state.flick.isLikely { state.cover = .spent; cover(false) }
            return edge.map { ($0, start) }
        }), let action = actions.flicks[edge] {
            // El puntero se ha ido con el dedo: vuelve a donde estaba.
            hold(start)
            hold(nil)
            cover(false)
            tapped(action)
            vibrate?(.step)
            vibrate?(.end)
        }
        guard !actions.edges.isEmpty else { return }
        state.withLock { state in
            var held = state.pointer
            let output = state.slide.update(touches) {
                held = pointer()
                // Lo que empieza en una esquina en uso es un toque, no un deslizamiento.
                return !(touches.first.map(corners.contains) ?? false) && isFree()
            }
            state.pointer = held
            switch output {
            case .none: break
            case .end:
                hold(nil)
                state.heldAt = -.infinity
                if state.slide.isLifted, state.slip.happened(liftingAt: time) { perform(.slipped) }
                state.slip = LiftSlip()
                if state.picksWindow { perform(.windowsEnd) }
                if state.picks { perform(.pickEnd(isLifted: state.slide.isLifted)) }
                (state.isSpent, state.picksWindow, state.picks, state.scrollRest) = (false, false, false, 0)
                vibrate?(.end)
            case .slide(let edge, let steps):
                // Recolocarlo es lo que más cuesta de todo el gesto, y macOS ya lo deja quieto un cuarto de segundo: solo si se mueve, o antes de que pase.
                let now = pointer()
                if time - state.heldAt >= 0.1 || abs(now.x - held.x) > 0.5 || abs(now.y - held.y) > 0.5 {
                    hold(held)
                    state.heldAt = time
                }
                guard let action = actions.edges[edge] else { break }
                if action == .scroll { scroll(edge, &state) }
                // Una sola vibración aunque un deslizamiento rápido junte varios pasos.
                else if steps != 0, slid(action, steps, edge, &state) {
                    vibrate?(.step)
                    if state.picks || state.picksWindow { state.slip.stepped(at: time) }
                }
            }
        }
    }

    /// En los laterales va en el mismo sentido que con dos dedos; arriba y abajo, hacia la derecha avanza. No vibra: no hay pasos.
    private func scroll(_ edge: EdgeSlide.Edge, _ state: inout State) {
        let total = state.scrollRest + state.slide.advance * all.scrollPoints * (edge.isSide && !isNatural() ? 1 : -1), points = total.rounded(.towardZero)
        state.scrollRest = total - points
        if points != 0 { perform(.scroll(Int(points))) }
    }

    /// `false` si ya no quedaba nada que hacer en este gesto.
    private func slid(_ action: EdgeActions.Slide, _ steps: Int, _ edge: EdgeSlide.Edge, _ state: inout State) -> Bool {
        func press(_ up: Key, _ down: Key, times: Int, canBeFine: Bool = false) {
            let press = canBeFine && isFine() ? pressFine : self.press
            for _ in 0..<times { press(steps > 0 ? up : down) }
        }
        switch action {
        case .volume: press(.soundUp, .soundDown, times: abs(steps), canBeFine: true)
        case .brightness: press(.brightnessUp, .brightnessDown, times: abs(steps), canBeFine: true)
        case .keyboardLight: press(.lightUp, .lightDown, times: abs(steps))
        case .seek: perform(.seek(steps))
        case .tabs: perform(.tabs(steps))
        case .undo: perform(.undo(steps))
        case .cursor: perform(.cursor(steps, byLines: edge.isSide))
        case .scroll: return false
        case .windows:
            state.picksWindow = true
            perform(.windows(steps))
        case .clips, .timer:
            state.picks = true
            perform(action == .clips ? .clips(steps) : .timer(steps))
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
        case .notes: perform(.notes)
        }
    }

    /// Ni escribiendo, que es cuando la palma roza el borde, ni con un botón pulsado. Solo mira cuánto hace de la última
    /// tecla; no sabe cuál fue.
    static func isFree() -> Bool {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) > 0.5
            && !CGEventSource.buttonState(.hidSystemState, button: .left)
    }

    /// «Desplazamiento natural» de macOS, encendido de serie: la página sigue al dedo. `isReversed` es si Brisa le da la vuelta.
    static func isNatural(isReversed: Bool = false, defaults: UserDefaults = .standard) -> Bool {
        (defaults.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true) != isReversed
    }

    static func isOptionDown() -> Bool { CGEventSource.flagsState(.hidSystemState).contains(.maskAlternate) }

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

    /// Con Mayúsculas y ⌥, macOS avanza un cuarto de paso y enseña su indicador. Solo con ⌥ abriría sus Ajustes.
    static func post(_ key: Key, isFine: Bool = false) {
        DispatchQueue.main.async {
            for phase in [0xA, 0xB] {
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(phase << 8)).union(isFine ? [.shift, .option] : []), timestamp: 0, windowNumber: 0,
                                   context: nil, subtype: 8, data1: key.rawValue << 16 | phase << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
            }
        }
    }
}
