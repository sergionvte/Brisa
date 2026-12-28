import AppKit
import Synchronization

/// Un dedo que se apoya justo en un borde del trackpad y se desliza por él. Cualquier otra cosa se descarta hasta
/// levantarlo: empezar más adentro, apartarse del borde, usar más dedos o estar escribiendo.
struct EdgeSlide {
    /// Los bordes que escuchan: los laterales, de abajo arriba, o el de arriba y el de abajo, de izquierda a derecha.
    enum Axis { case vertical, horizontal }
    enum Edge { case left, right, top, bottom }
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
    private struct Limits {
        /// Unos 4 mm en un MacBook: el dedo queda medio fuera.
        var startWidth: Double
        var keepWidth: Double
        /// Unos 6 mm antes de reconocerlo, para que un roce no cuente.
        var threshold: Double
        /// Cuánto puede apartarse del borde: siempre un poco, y más cuanto más avanza.
        var drift, driftRatio: Double
    }
    private static let sides = Limits(startWidth: 0.03, keepWidth: 0.08, threshold: 0.07, drift: 0.02, driftRatio: 1 / 3)
    private static let topAndBottom = Limits(startWidth: 0.05, keepWidth: 0.13, threshold: 0.045, drift: 0.035, driftRatio: 0.85)
    /// Recorrido de cada paso: de un extremo al otro caben los 16 de macOS.
    static let step = 0.05

    private enum State {
        case idle, ignored
        case waiting(Edge, Touch)
        case sliding(Edge, id: Int32, from: Double)
    }
    private var state = State.idle
    private let axis: Axis
    private let limits: Limits

    init(axis: Axis = .vertical) { (self.axis, limits) = (axis, axis == .vertical ? Self.sides : Self.topAndBottom) }

    /// Lo recorrido a lo largo del borde y lo separado del lado izquierdo o de abajo.
    private func along(_ touch: Touch) -> Double { axis == .vertical ? touch.y : touch.x }
    private func across(_ touch: Touch) -> Double { axis == .vertical ? touch.x : touch.y }

    private func edge(at touch: Touch, width: Double) -> Edge? {
        let position = across(touch)
        if position <= width { return axis == .vertical ? .left : .bottom }
        if position >= 1 - width { return axis == .vertical ? .right : .top }
        return nil
    }

    /// `canStart` solo se consulta cuando un dedo se apoya en el borde.
    mutating func update(_ touches: [Touch], canStart: () -> Bool) -> Output {
        guard let touch = touches.first else { return finish(.idle) }
        guard touches.count == 1 else { return finish(.ignored) }
        switch state {
        case .ignored: return .none
        case .idle:
            if let edge = edge(at: touch, width: limits.startWidth), canStart() { state = .waiting(edge, touch) } else { state = .ignored }
            return .none
        case .waiting(let edge, let start):
            let drift = abs(across(touch) - across(start)), advance = along(touch) - along(start)
            guard touch.id == start.id, self.edge(at: touch, width: limits.keepWidth) == edge,
                  drift <= max(limits.drift, abs(advance) * limits.driftRatio) else { return finish(.ignored) }
            guard abs(advance) >= limits.threshold else { return .none }
            state = .sliding(edge, id: touch.id, from: along(touch))
            return .slide(edge, steps: advance > 0 ? 1 : -1)
        case .sliding(let edge, let id, let from):
            guard touch.id == id, self.edge(at: touch, width: limits.keepWidth) == edge else { return finish(.ignored) }
            let steps = Int((along(touch) - from) / Self.step)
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

/// Volumen en el borde derecho o el de arriba, y brillo en el izquierdo o el de abajo. Pulsa las mismas teclas que el teclado, así que macOS enseña
/// su indicador y elige la salida de sonido y la pantalla. Lo llama el hilo del trackpad.
final class EdgeControl: Sendable {
    /// Teclas especiales de macOS (`NX_KEYTYPE_…`).
    enum Key: Int { case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3 }

    private let state: Mutex<(slide: EdgeSlide, pointer: CGPoint)>
    private let canStart: @Sendable () -> Bool
    private let press: @Sendable (Key) -> Void
    /// Con `nil`, vuelve a soltarlo.
    private let hold: @Sendable (CGPoint?) -> Void
    enum Vibration { case step, end }
    /// Se nota en el dedo a cada paso; nulo si no se quiere.
    private let vibrate: (@Sendable (Vibration) -> Void)?

    init(axis: EdgeSlide.Axis = .vertical, canStart: @escaping @Sendable () -> Bool = EdgeControl.isFree, press: @escaping @Sendable (Key) -> Void = EdgeControl.post,
         hold: @escaping @Sendable (CGPoint?) -> Void = EdgeControl.holdPointer, vibrate: (@Sendable (Vibration) -> Void)? = nil) {
        state = Mutex((slide: EdgeSlide(axis: axis), pointer: .zero))
        (self.canStart, self.press, self.hold, self.vibrate) = (canStart, press, hold, vibrate)
    }

    func touchesChanged(_ touches: [EdgeSlide.Touch]) {
        state.withLock { state in
            var pointer = state.pointer
            let output = state.slide.update(touches) {
                pointer = CGEvent(source: nil)?.location ?? .zero
                return canStart()
            }
            state.pointer = pointer
            switch output {
            case .none: break
            case .end:
                hold(nil)
                vibrate?(.end)
            case .slide(let edge, let steps):
                hold(pointer)
                let key: Key = edge == .right || edge == .top ? (steps > 0 ? .soundUp : .soundDown) : (steps > 0 ? .brightnessUp : .brightnessDown)
                for _ in 0..<abs(steps) { press(key) }
                // Una sola vez aunque un deslizamiento rápido junte varios pasos.
                if steps != 0 { vibrate?(.step) }
            }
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
