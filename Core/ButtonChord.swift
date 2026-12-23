/// Izquierdo y derecho a la vez = clic central, como `Emulate3Buttons` en Linux.
/// El primer botón se retiene un momento por si llega el otro.
struct ButtonChord {
    /// Lo que se espera al segundo botón; el mismo margen que usa Linux.
    static let window = 0.05
    /// Puntos que puede moverse el ratón mientras se espera; más es que se está arrastrando.
    static let slop = 4.0

    enum Button { case left, right }
    enum Input { case down(Button), up(Button), dragged(Button) }
    enum Action {
        case pass
        /// Guardar el evento y no entregarlo todavía.
        case hold
        /// Entregar lo guardado y después este.
        case releaseHeldThenPass
        case middleDown, middleDragged, middleUp
        /// El puntero se mueve, pero nadie debe ver un arrastre.
        case move
        case swallow
    }

    private enum State {
        case idle
        case waiting(Button)
        /// Botones que siguen pulsados; el central se suelta con el primero que se levanta.
        case middle(pressed: Set<Button>, isDown: Bool)
    }
    private var state = State.idle

    var isMiddleDown: Bool { if case .middle(_, true) = state { true } else { false } }

    mutating func handle(_ input: Input) -> Action {
        switch (state, input) {
        case (.idle, .down(let button)):
            state = .waiting(button)
            return .hold
        case (.idle, _): return .pass
        case (.waiting(let first), .down(let second)) where first != second:
            state = .middle(pressed: [first, second], isDown: true)
            return .middleDown
        case (.waiting, .dragged): return .move
        case (.waiting, _):
            state = .idle
            return .releaseHeldThenPass
        case (.middle(_, let isDown), .dragged): return isDown ? .middleDragged : .move
        case (.middle(let pressed, let isDown), .down(let button)):
            state = .middle(pressed: pressed.union([button]), isDown: isDown)
            return .swallow
        case (.middle(let pressed, let isDown), .up(let button)):
            let rest = pressed.subtracting([button])
            state = rest.isEmpty ? .idle : .middle(pressed: rest, isDown: false)
            return isDown ? .middleUp : .swallow
        }
    }

    /// Se acabó la espera. Devuelve `true` si hay que entregar lo guardado.
    mutating func expire() -> Bool {
        guard case .waiting = state else { return false }
        state = .idle
        return true
    }
}
