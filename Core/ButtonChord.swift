/// Izquierdo y derecho a la vez = clic central, como `Emulate3Buttons` en Linux.
/// Al bajar el primero se espera un momento por si llega el otro; si no llega, pasa tal cual.
struct ButtonChord {
    /// Lo que se espera al segundo botón; el mismo margen que usa Linux.
    static let window = 0.05
    /// Puntos que puede moverse el ratón mientras se espera; más es que se está arrastrando.
    static let slop = 4.0

    enum Button {
        case left, right
        var other: Button { self == .left ? .right : .left }
    }
    enum Input { case down(Button), up(Button), dragged(Button) }
    enum Action {
        case pass
        case middleDown, middleDragged, middleUp
        /// El puntero se mueve, pero nadie debe ver un arrastre.
        case move
        case swallow
    }

    private enum State {
        case idle
        /// Botones ya entregados a la app: hasta que se suelten todos, cualquier otro es un clic normal.
        case delivered(Set<Button>)
        /// Botones que siguen pulsados; el central se suelta con el primero que se levanta.
        case middle(pressed: Set<Button>, isDown: Bool)
    }
    private var state = State.idle

    var isMiddleDown: Bool { if case .middle(_, true) = state { true } else { false } }

    /// `joins` espera al otro botón y dice si ha llegado. Solo se pregunta al bajar el primero.
    mutating func handle(_ input: Input, joins: (Button) -> Bool) -> Action {
        switch (state, input) {
        case (.idle, .down(let button)):
            guard joins(button.other) else {
                state = .delivered([button])
                return .pass
            }
            state = .middle(pressed: [button, button.other], isDown: true)
            return .middleDown
        case (.delivered(let buttons), .down(let button)) where buttons == [button]:
            // Se perdió el aviso de que se soltó: se empieza de nuevo.
            state = .idle
            return handle(input, joins: joins)
        case (.delivered(let buttons), .down(let button)):
            state = .delivered(buttons.union([button]))
            return .pass
        case (.delivered(let buttons), .up(let button)):
            let rest = buttons.subtracting([button])
            state = rest.isEmpty ? .idle : .delivered(rest)
            return .pass
        case (.idle, _), (.delivered, _): return .pass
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
}
