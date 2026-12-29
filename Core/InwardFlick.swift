import Foundation

/// Un dedo que entra desde un borde del trackpad hacia el centro, rápido y recto, y se levanta enseguida. Se parece mucho a mover el
/// puntero: ante la duda, no es el gesto, y solo se sabe al levantar el dedo.
struct InwardFlick {
    /// Las distancias van en altos del trackpad, unos 8 cm en un MacBook: así miden lo mismo en los dos sentidos.
    struct Limits {
        var distance = 0.25
        var duration = 0.25
        /// Cuánto puede torcerse: siempre un poco, y más cuanto más avanza.
        var drift = 0.02, driftRatio = 0.2
    }
    private static let width = 1.6

    private enum State {
        case idle, ignored
        case moving([EdgeSlide.Edge], from: EdgeSlide.Touch, last: EdgeSlide.Touch, since: TimeInterval)
    }
    private var state = State.idle
    private let edges: [EdgeSlide.Edge], limits: Limits

    init(edges: some Sequence<EdgeSlide.Edge>, limits: Limits = .init()) { (self.edges, self.limits) = (EdgeSlide.Edge.allCases.filter(Set(edges).contains), limits) }

    /// Devuelve el borde al levantar el dedo. `canStart` solo se consulta cuando un dedo se apoya en uno.
    mutating func update(_ touches: [EdgeSlide.Touch], at time: TimeInterval, canStart: () -> Bool) -> EdgeSlide.Edge? {
        guard let touch = touches.first else {
            defer { state = .idle }
            guard case .moving(let edges, let start, let last, let since) = state, time - since <= limits.duration else { return nil }
            return edges.first { Self.moved($0, start, last).inward >= limits.distance }
        }
        guard touches.count == 1 else {
            state = .ignored
            return nil
        }
        switch state {
        case .ignored: break
        case .idle:
            let near = edges.filter { $0.touches(touch) }
            state = !near.isEmpty && canStart() ? .moving(near, from: touch, last: touch, since: time) : .ignored
        case .moving(let edges, let start, let last, let since):
            let left = edges.filter { edge in
                let moved = Self.moved(edge, start, touch)
                // Ni torcerse ni volver atrás.
                return abs(moved.aside) <= limits.drift + max(0, moved.inward) * limits.driftRatio && moved.inward >= Self.moved(edge, start, last).inward - 0.01
            }
            state = !left.isEmpty && touch.id == start.id && time - since <= limits.duration ? .moving(left, from: start, last: touch, since: since) : .ignored
        }
        return nil
    }

    private static func moved(_ edge: EdgeSlide.Edge, _ from: EdgeSlide.Touch, _ to: EdgeSlide.Touch) -> (inward: Double, aside: Double) {
        let x = (to.x - from.x) * width, y = to.y - from.y
        return switch edge {
        case .left: (x, y)
        case .right: (-x, y)
        case .bottom: (y, x)
        case .top: (-y, x)
        }
    }
}
