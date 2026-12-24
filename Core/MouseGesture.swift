import CoreGraphics
import Foundation

/// Lo que se hace con el ratón mientras los dos botones están pulsados: sin moverlo es un toque;
/// al moverlo, un deslizamiento que sigue la mano en la primera dirección que toma.
struct MouseGesture {
    /// Puntos que se perdonan al pulsar: menos que esto es un toque.
    static let threshold = 8.0
    /// Puntos que mueven un escritorio entero o a abrir Mission Control del todo.
    static let travel = (horizontal: 1050.0, vertical: 400.0)
    /// Solo cuenta el movimiento más reciente: si se para antes de soltar, no hay impulso.
    static let recent = 0.1

    /// Al soltar, velocidad máxima hacia fuera por cada escritorio que falte: el impulso termina el cambio, pero no empuja al siguiente.
    static let finish = 10.0

    /// Un paso por fotograma, como el trackpad: con ratones muy rápidos, más pasos atrasan la animación.
    static let frame = 0.008

    enum End { case tap, swipe([CGEvent]) }

    /// Avance que macOS cuenta como un escritorio entero; ver `Spaces`.
    private let desktop: Double

    private var offset = CGVector.zero
    private var swipe: DockSwipe?
    /// Lo avanzado que aún no se ha enviado.
    private var pending = 0.0
    private var lastStep = -Double.infinity
    private var samples: [(time: TimeInterval, progress: Double)] = []

    init(desktop: Double = 1) { self.desktop = desktop }

    var axis: DockSwipe.Axis? { swipe?.axis }
    var progress: Double { (swipe?.progress ?? 0) + pending }

    /// `dy` crece hacia abajo, como en los eventos del ratón.
    mutating func move(dx: Double, dy: Double, at time: TimeInterval) -> [CGEvent] {
        guard dx != 0 || dy != 0 else { return [] }
        var step = CGVector(dx: dx, dy: dy), phase = DockSwipe.Phase.changed
        if swipe == nil {
            offset.dx += dx
            offset.dy += dy
            guard hypot(offset.dx, offset.dy) >= Self.threshold else { return [] }
            swipe = DockSwipe(axis: abs(offset.dx) >= abs(offset.dy) ? .horizontal : .vertical)
            (step, phase) = (offset, .began)
        }
        pending += axis == .horizontal ? step.dx / Self.travel.horizontal * desktop : -step.dy / Self.travel.vertical
        // Un escritorio por gesto. Lo que se pase no se acumula: al volver, responde al momento.
        if axis == .horizontal { pending = min(max(progress, -desktop), desktop) - (swipe?.progress ?? 0) }
        samples.removeAll { time - $0.time > Self.recent }
        samples.append((time, progress))
        guard time - lastStep >= Self.frame else { return [] }
        lastStep = time
        defer { pending = 0 }
        return swipe?.advance(by: pending, phase: phase) ?? []
    }

    /// Avance por segundo en el último instante.
    func speed(at time: TimeInterval) -> Double {
        guard let first = samples.first(where: { time - $0.time <= Self.recent }), time > first.time else { return 0 }
        let speed = (progress - first.progress) / max(time - first.time, 0.01)
        guard axis == .horizontal else { return speed }
        return min(max(speed, -(desktop + progress) * Self.finish), (desktop - progress) * Self.finish)
    }

    func end(at time: TimeInterval) -> End { swipe.map { .swipe($0.end(adding: pending, speed: speed(at: time))) } ?? .tap }
}
