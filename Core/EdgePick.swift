import Foundation
import Observation

/// Recorrer una lista con un dedo en un borde del trackpad. Hacia donde se empieza es avanzar, así vale desde cualquier punta;
/// volver más atrás del principio es no elegir nada.
struct EdgePick: Equatable, Sendable {
    let count: Int
    private(set) var index = 0
    /// 1 si avanza hacia la derecha o hacia arriba, y -1 si es al revés. Cero, sin empezar.
    private(set) var way = 0
    /// El primer paso enseña «ninguno», y desde ahí se sigue: con un temporizador en marcha, quitarlo es lo más a mano.
    let startsEmpty: Bool

    init(count: Int, startsEmpty: Bool = false) { (self.count, self.startsEmpty) = (count, startsEmpty) }

    /// Nulo si se ha vuelto atrás del todo, o si no hay nada que elegir.
    var chosen: Int? { (0..<count).contains(index) ? index : nil }

    mutating func move(_ steps: Int) {
        guard steps != 0 else { return }
        // El primer paso solo lo enseña, con lo primero ya elegido.
        if way == 0 { (way, index) = (steps.signum(), abs(steps) - (startsEmpty ? 2 : 1)) } else { index += steps * way }
        index = min(max(index, -1), count - 1)
    }
    /// El más cercano a donde se está, sin moverse.
    fileprivate mutating func settle(at place: Int) { index = min(max(place, -1), count - 1) }
}

/// Lo que se elige para el temporizador: minutos y, con ⌥, los segundos a partir de los que ya había. Si se empieza con ⌥, desde cero:
/// bajar de un minuto hacia atrás pide más borde del que suele quedar detrás del dedo.
struct TimerPick: Equatable, Sendable {
    /// De cuánto en cuánto van los segundos, y hasta dónde llegan: lo mismo que los minutos.
    static let step = 5, longest = Countdown.choices.last! * 60
    private(set) var minutes: EdgePick
    /// Nulo mientras se eligen minutos; cero es no poner ninguno.
    private(set) var fine: Int?

    /// `replaces` es si ya hay uno en marcha.
    init(replaces: Bool = false) { minutes = EdgePick(count: Countdown.choices.count, startsEmpty: replaces) }

    /// Lo elegido, en segundos; nulo si no se quiere ninguno.
    var seconds: Int? { fine.map { $0 == 0 ? nil : $0 } ?? minutes.chosen.map { Countdown.choices[$0] * 60 } }

    /// Al pulsar o soltar ⌥. Lo afinado se queda; si no se ha tocado, vuelve a los minutos.
    mutating func refine(_ isOn: Bool) {
        guard minutes.way != 0 else { return }
        if isOn { fine = fine ?? seconds ?? 0 } else if let fine, let same = fine == 0 ? -1 : Countdown.choices.firstIndex(of: fine / 60), fine % 60 == 0 {
            minutes.settle(at: same)
            self.fine = nil
        }
    }

    mutating func move(_ steps: Int, isFine: Bool) {
        guard steps != 0 else { return refine(isFine) }
        // El primer paso enseña lo primero: un minuto o, con ⌥, cinco segundos.
        guard minutes.way != 0 else {
            minutes.move(steps)
            if isFine { fine = min((abs(steps) - (minutes.startsEmpty ? 1 : 0)) * Self.step, Self.longest) }
            return
        }
        if isFine {
            refine(true)
            fine = fine.map { min(max($0 + steps * minutes.way * Self.step, 0), Self.longest) }
            return
        }
        var steps = steps
        if let fine {
            // De vuelta a los minutos: el primer paso va al más cercano hacia donde va el dedo.
            let isUp = steps * minutes.way > 0
            minutes.settle(at: isUp ? Countdown.choices.firstIndex { $0 * 60 > fine } ?? Countdown.choices.count - 1 : Countdown.choices.lastIndex { $0 * 60 < fine } ?? -1)
            self.fine = nil
            steps -= steps.signum()
        }
        minutes.move(steps)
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
    @ObservationIgnored var finished: (_ seconds: Int) -> Void = { _ in }
    @ObservationIgnored private var waiting: Task<Void, Never>?

    init() {}

    nonisolated static func minutes(until end: Date, from now: Date) -> Int { max(0, Int((end.timeIntervalSince(now) / 60).rounded(.up))) }

    /// `time` es lo que tarda, aparte para las pruebas.
    func start(seconds: Int, in time: Double? = nil) {
        stop()
        let end = Date.now.addingTimeInterval(time ?? Double(seconds))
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
            finished(seconds)
        }
    }
    func stop() {
        waiting?.cancel()
        (waiting, end, minutesLeft) = (nil, nil, 0)
    }

    /// «8 min» o «1 h y 30 min», como lo escribe cada idioma.
    nonisolated static func text(_ minutes: Int, locale: Locale = .current) -> String { text(seconds: minutes * 60, locale: locale) }
    nonisolated static func text(seconds: Int, locale: Locale = .current) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated).locale(locale))
    }
    /// «8:25» o «1:10:05»: con segundos se lee mejor como en un reloj, y no cambia de ancho.
    nonisolated static func clock(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
    }
}
