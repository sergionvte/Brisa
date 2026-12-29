import Foundation
import Synchronization

/// Dos toques rápidos de un dedo en una esquina del trackpad.
struct CornerTap {
    enum Corner: String, CaseIterable, Sendable { case topLeft, topRight, bottomLeft, bottomRight }

    /// Alrededor de un centímetro en un MacBook: el trackpad es más ancho que alto.
    static let size = (width: 0.08, height: 0.125)
    static let maximumDuration = 0.25
    /// Lo que puede pasar entre un toque y el siguiente.
    static let maximumGap = 0.35
    static let maximumDrift = 0.04

    private enum State {
        case idle, ignored
        case down(Corner, EdgeSlide.Touch, since: TimeInterval, isSecond: Bool)
        case lifted(Corner, at: TimeInterval)
        case done(at: TimeInterval)
    }
    private var state = State.idle
    let active: Set<Corner>

    init(active: Set<Corner>) { self.active = active }

    /// La esquina en uso donde está el dedo.
    func corner(at touch: EdgeSlide.Touch) -> Corner? {
        let isLeft = touch.x <= Self.size.width, isBottom = touch.y <= Self.size.height
        guard isLeft || touch.x >= 1 - Self.size.width, isBottom || touch.y >= 1 - Self.size.height else { return nil }
        let corner: Corner = isBottom ? (isLeft ? .bottomLeft : .bottomRight) : (isLeft ? .topLeft : .topRight)
        return active.contains(corner) ? corner : nil
    }

    /// Devuelve la esquina al levantar el dedo por segunda vez.
    mutating func update(_ touches: [EdgeSlide.Touch], at time: TimeInterval, canStart: () -> Bool) -> Corner? {
        guard let touch = touches.first else {
            switch state {
            case .down(let corner, _, let since, let isSecond):
                guard time - since <= Self.maximumDuration else { state = .idle; break }
                state = isSecond ? .done(at: time) : .lifted(corner, at: time)
                return isSecond ? corner : nil
            case .ignored: state = .idle
            case .idle, .lifted, .done: break
            }
            return nil
        }
        guard touches.count == 1 else {
            state = .ignored
            return nil
        }
        switch state {
        case .ignored: break
        case .down(_, let start, _, _):
            if touch.id != start.id || hypot(touch.x - start.x, touch.y - start.y) > Self.maximumDrift { state = .ignored }
        case .lifted(let corner, let last) where self.corner(at: touch) == corner && time - last <= Self.maximumGap:
            state = .down(corner, touch, since: time, isSecond: true)
        case .idle, .lifted, .done:
            if let corner = corner(at: touch), canStart() { state = .down(corner, touch, since: time, isSecond: false) } else { state = .ignored }
        }
        return nil
    }

    enum Click { case ignore, pass, wait }
    /// Con «Tocar para hacer clic», macOS convierte cada toque en un clic. Los de la esquina no deben llegar a lo que haya debajo;
    /// los que se hacen apretando, sí. Con el primer dedo aún apoyado no se distinguen: hay que esperar a ver si lo levanta.
    func click(at time: TimeInterval) -> Click {
        switch state {
        case .down(_, _, let since, let isSecond): isSecond ? .ignore : time - since <= Self.maximumDuration ? .wait : .pass
        case .lifted(_, let last), .done(let last): time - last <= Self.maximumGap ? .ignore : .pass
        case .idle, .ignored: .pass
        }
    }

    /// Se ha apretado: ya no es un toque.
    mutating func cancel() { state = .ignored }
}

/// Lo que comparten el hilo del trackpad y el de los clics.
final class CornerWatch: Sendable {
    private let tap: Mutex<CornerTap>
    init(active: Set<CornerTap.Corner>) { tap = Mutex(CornerTap(active: active)) }

    /// Otra app, otras esquinas.
    func activate(_ corners: Set<CornerTap.Corner>) { tap.withLock { if $0.active != corners { $0 = CornerTap(active: corners) } } }

    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func contains(_ touch: EdgeSlide.Touch) -> Bool { tap.withLock { $0.corner(at: touch) != nil } }
    func update(_ touches: [EdgeSlide.Touch], at time: TimeInterval = now, canStart: () -> Bool) -> CornerTap.Corner? {
        tap.withLock { $0.update(touches, at: time, canStart: canStart) }
    }

    /// `true` si el clic viene de tocar una esquina. Espera como mucho 12 ms, y solo con el dedo en ella.
    func takesClick() -> Bool {
        let end = Self.now + 0.012
        while true {
            switch tap.withLock({ $0.click(at: Self.now) }) {
            case .ignore: return true
            case .wait where Self.now < end: usleep(1000)
            case .pass, .wait:
                tap.withLock { $0.cancelIfDown() }
                return false
            }
        }
    }
}

private extension CornerTap {
    mutating func cancelIfDown() { if case .down = state { cancel() } }
}
