import AppKit
import Synchronization

/// Un dedo que se apoya justo en el borde del trackpad y sube o baja. Cualquier otra cosa se descarta hasta levantarlo:
/// empezar más adentro, moverse de lado, usar más dedos o estar escribiendo.
struct EdgeSlide {
    enum Edge { case left, right }
    struct Touch: Equatable {
        var id: Int32
        /// De 0 a 1; el origen está abajo a la izquierda.
        var x, y: Double
    }
    enum Output: Equatable {
        case none
        /// Empieza a deslizar o sigue: el puntero debe quedarse quieto. `steps` es positivo hacia arriba.
        case slide(Edge, steps: Int)
        case end
    }

    /// Unos 4 mm en un MacBook: el dedo queda medio fuera.
    static let startWidth = 0.03
    static let keepWidth = 0.08
    /// Unos 6 mm antes de reconocerlo, para que un roce no cuente.
    static let threshold = 0.07
    /// Recorrido de cada paso: de abajo arriba caben los 16 de macOS.
    static let step = 0.05

    private enum State {
        case idle, ignored
        case waiting(Edge, Touch)
        case sliding(Edge, id: Int32, from: Double)
    }
    private var state = State.idle

    static func edge(at x: Double, width: Double) -> Edge? { x <= width ? .left : x >= 1 - width ? .right : nil }

    /// `canStart` solo se consulta cuando un dedo se apoya en el borde.
    mutating func update(_ touches: [Touch], canStart: () -> Bool) -> Output {
        guard let touch = touches.first else { return finish(.idle) }
        guard touches.count == 1 else { return finish(.ignored) }
        switch state {
        case .ignored: return .none
        case .idle:
            if let edge = Self.edge(at: touch.x, width: Self.startWidth), canStart() { state = .waiting(edge, touch) } else { state = .ignored }
            return .none
        case .waiting(let edge, let start):
            let dx = abs(touch.x - start.x), dy = touch.y - start.y
            guard touch.id == start.id, Self.edge(at: touch.x, width: Self.keepWidth) == edge, dx <= max(0.02, abs(dy) / 3) else { return finish(.ignored) }
            guard abs(dy) >= Self.threshold else { return .none }
            state = .sliding(edge, id: touch.id, from: touch.y)
            return .slide(edge, steps: dy > 0 ? 1 : -1)
        case .sliding(let edge, let id, let from):
            guard touch.id == id, Self.edge(at: touch.x, width: Self.keepWidth) == edge else { return finish(.ignored) }
            let steps = Int((touch.y - from) / Self.step)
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

/// Volumen en el borde derecho y brillo en el izquierdo. Pulsa las mismas teclas que el teclado, así que macOS enseña
/// su indicador y elige la salida de sonido y la pantalla. Lo llama el hilo del trackpad.
final class EdgeControl: Sendable {
    /// Teclas especiales de macOS (`NX_KEYTYPE_…`).
    enum Key: Int { case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3 }

    private let state = Mutex((slide: EdgeSlide(), pointer: CGPoint.zero))
    private let canStart: @Sendable () -> Bool
    private let press: @Sendable (Key) -> Void
    /// Con `nil`, vuelve a soltarlo.
    private let hold: @Sendable (CGPoint?) -> Void

    init(canStart: @escaping @Sendable () -> Bool = EdgeControl.isFree, press: @escaping @Sendable (Key) -> Void = EdgeControl.post,
         hold: @escaping @Sendable (CGPoint?) -> Void = EdgeControl.holdPointer) {
        (self.canStart, self.press, self.hold) = (canStart, press, hold)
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
            case .end: hold(nil)
            case .slide(let edge, let steps):
                hold(pointer)
                let key: Key = edge == .right ? (steps > 0 ? .soundUp : .soundDown) : (steps > 0 ? .brightnessUp : .brightnessDown)
                for _ in 0..<abs(steps) { press(key) }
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

    static func post(_ key: Key) {
        DispatchQueue.main.async {
            for phase in [0xA, 0xB] {
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(phase << 8)), timestamp: 0, windowNumber: 0,
                                   context: nil, subtype: 8, data1: key.rawValue << 16 | phase << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
            }
        }
    }
}
