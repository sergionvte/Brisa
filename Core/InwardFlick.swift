import Foundation

/// Un dedo que entra desde un borde del trackpad hacia el centro, rápido y recto, y se levanta enseguida. Se parece mucho a mover el
/// puntero: ante la duda, no es el gesto, y solo se sabe al levantar el dedo.
struct InwardFlick {
    /// Las distancias van en altos del trackpad, unos 8 cm en un MacBook: así miden lo mismo en los dos sentidos.
    struct Limits {
        var distance = 0.2
        /// Desde que el dedo empieza a moverse: antes puede esperar un momento en el borde.
        var duration = 0.3, rest = 0.5
        /// Cuánto puede torcerse: siempre un poco, y más cuanto más avanza.
        var drift = 0.025, driftRatio = 0.35
        /// Parte de su mayor velocidad que conserva al levantarse. Al llevar el puntero a un sitio, el dedo frena antes.
        var liftSpeed = 0.5
        /// Más despacio, en altos por segundo, ni se parece.
        var likelySpeed = 1.5
    }
    private static let width = 1.6

    private struct Path {
        var edges: [EdgeSlide.Edge]
        let start: EdgeSlide.Touch
        var last: EdgeSlide.Touch
        /// Cuándo se apoyó, cuándo empezó a moverse y cuándo llegó el último aviso.
        let touched: TimeInterval
        var since, time: TimeInterval
        var isMoving = false
        var speed = 0.0, topSpeed = 0.0
    }
    private enum State { case idle, ignored, moving(Path) }
    private var state = State.idle
    private let edges: [EdgeSlide.Edge], limits: Limits

    init(edges: some Sequence<EdgeSlide.Edge>, limits: Limits = .init()) { (self.edges, self.limits) = (EdgeSlide.Edge.allCases.filter(Set(edges).contains), limits) }

    /// Por ahora va como el gesto: entra deprisa y sin frenar.
    var isLikely: Bool {
        guard case .moving(let path) = state else { return false }
        return path.isMoving && path.speed >= max(limits.likelySpeed, path.topSpeed * limits.liftSpeed)
    }

    /// Devuelve el borde al levantar el dedo. `canStart` solo se consulta cuando un dedo se apoya en uno.
    mutating func update(_ touches: [EdgeSlide.Touch], at time: TimeInterval, canStart: () -> Bool) -> EdgeSlide.Edge? {
        guard let touch = touches.first else {
            defer { state = .idle }
            guard case .moving(let path) = state, time - path.since <= limits.duration, path.speed >= path.topSpeed * limits.liftSpeed else { return nil }
            return path.edges.first { Self.moved($0, path.start, path.last).inward >= limits.distance }
        }
        guard touches.count == 1 else {
            state = .ignored
            return nil
        }
        switch state {
        case .ignored: break
        case .idle:
            let near = edges.filter { $0.touches(touch) }
            state = !near.isEmpty && canStart() ? .moving(Path(edges: near, start: touch, last: touch, touched: time, since: time, time: time)) : .ignored
        case .moving(let path): state = follow(path, touch, time).map(State.moving) ?? .ignored
        }
        return nil
    }

    /// Nulo si ya no puede ser.
    private func follow(_ old: Path, _ touch: EdgeSlide.Touch, _ time: TimeInterval) -> Path? {
        guard touch.id == old.start.id else { return nil }
        var path = old
        path.edges.removeAll { edge in
            let moved = Self.moved(edge, path.start, touch)
            // Ni torcerse ni volver atrás.
            return abs(moved.aside) > limits.drift + max(0, moved.inward) * limits.driftRatio || moved.inward < Self.moved(edge, path.start, path.last).inward - 0.01
        }
        guard !path.edges.isEmpty else { return nil }
        // El pulso no es moverse.
        if !path.isMoving {
            path.isMoving = path.edges.contains { Self.moved($0, path.start, touch).inward > 0.015 }
            if !path.isMoving { path.since = time }
        }
        guard time - path.since <= limits.duration, path.since - path.touched <= limits.rest else { return nil }
        let elapsed = time - path.time
        if elapsed > 0 {
            let now = hypot((touch.x - path.last.x) * Self.width, touch.y - path.last.y) / elapsed
            // La de las últimas centésimas: de un aviso a otro baila.
            path.speed += (now - path.speed) * min(1, elapsed / 0.02)
            path.topSpeed = max(path.topSpeed, path.speed)
        }
        (path.last, path.time) = (touch, time)
        return path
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
