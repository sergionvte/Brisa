import Foundation
import Observation

/// Recorrer una lista con un dedo en un borde del trackpad. Hacia donde se empieza es avanzar, así vale desde cualquier punta;
/// volver más atrás del principio es no elegir nada.
struct EdgePick: Equatable, Sendable {
    let count: Int
    private(set) var index = 0
    /// 1 si avanza hacia la derecha o hacia arriba, y -1 si es al revés. Cero, sin empezar.
    private(set) var way = 0

    init(count: Int) { self.count = count }

    /// Nulo si se ha vuelto atrás del todo, o si no hay nada que elegir.
    var chosen: Int? { (0..<count).contains(index) ? index : nil }

    mutating func move(_ steps: Int) {
        guard steps != 0 else { return }
        // El primer paso solo lo enseña, con lo primero ya elegido.
        if way == 0 { (way, index) = (steps.signum(), abs(steps) - 1) } else { index += steps * way }
        index = min(max(index, -1), count - 1)
    }
}

/// El temporizador del borde. Solo hay uno, y se pierde al salir de Brisa.
@MainActor @Observable final class Countdown {
    static let shared = Countdown()
    /// De minuto en minuto al principio, y a saltos después: todo cabe en un borde.
    nonisolated static let choices = [1, 2, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25, 30, 45, 60, 90]

    /// Cuándo acaba; nulo si no hay ninguno.
    private(set) var end: Date?
    /// Los que quedan, contando el que está a medias. Solo cambia una vez por minuto.
    private(set) var minutesLeft = 0
    @ObservationIgnored var finished: (_ minutes: Int) -> Void = { _ in }
    @ObservationIgnored private var waiting: Task<Void, Never>?

    init() {}

    nonisolated static func minutes(until end: Date, from now: Date) -> Int { max(0, Int((end.timeIntervalSince(now) / 60).rounded(.up))) }

    func start(minutes: Int) { start(seconds: Double(minutes) * 60, minutes: minutes) }
    /// Aparte, para las pruebas.
    func start(seconds: Double, minutes: Int) {
        stop()
        let end = Date.now.addingTimeInterval(seconds)
        (self.end, minutesLeft) = (end, Self.minutes(until: end, from: .now))
        waiting = Task { [weak self] in
            // Se despierta una vez por minuto, para el número de la barra de menús. Si el Mac duerme, suena al despertar.
            while true {
                let left = end.timeIntervalSinceNow
                guard left > 0 else { break }
                let next = left - Double(Self.minutes(until: end, from: .now) - 1) * 60
                guard (try? await Task.sleep(for: .seconds(max(next, 0.01)), tolerance: .milliseconds(next < left ? 500 : 50))) != nil, let self else { return }
                let now = Self.minutes(until: end, from: .now)
                if now != minutesLeft { minutesLeft = now }
            }
            guard let self, !Task.isCancelled else { return }
            stop()
            finished(minutes)
        }
    }
    func stop() {
        waiting?.cancel()
        (waiting, end, minutesLeft) = (nil, nil, 0)
    }

    /// «8 min» o «1 h 30 min», como lo escribe cada idioma.
    nonisolated static func text(_ minutes: Int, locale: Locale = .current) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }
}
