import AppKit

/// Lo que suena al acabar el temporizador. Son los tonos del Reloj, que se leen de macOS: ni se copian ni van dentro de Brisa.
enum TimerSound: String, CaseIterable {
    case radar, chimes, crystals, harp, marimba, oldPhone, ripples, seaside, silk, slowRise, xylophone, none
    static let key = "timerSound"
    static var current: Self { UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .radar }

    var name: String {
        switch self {
        case .radar: String(localized: "Radar")
        case .chimes: String(localized: "Campanillas")
        case .crystals: String(localized: "Cristales")
        case .harp: String(localized: "Arpa")
        case .marimba: String(localized: "Marimba")
        case .oldPhone: String(localized: "Teléfono antiguo")
        case .ripples: String(localized: "Ondas")
        case .seaside: String(localized: "Junto al mar")
        case .silk: String(localized: "Seda")
        case .slowRise: String(localized: "Poco a poco")
        case .xylophone: String(localized: "Xilófono")
        case .none: String(localized: "Sin sonido")
        }
    }
    private var file: String {
        switch self {
        case .oldPhone: "Old Phone"
        case .seaside: "By The Seaside"
        case .slowRise: "Slow Rise"
        default: rawValue.capitalized
        }
    }

    /// Si una versión futura de macOS los cambia de sitio, suena uno de los de siempre.
    @MainActor func load() -> NSSound? {
        guard self != .none else { return nil }
        let url = URL(filePath: "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/\(file).m4r")
        return NSSound(contentsOf: url, byReference: true) ?? NSSound(named: "Glass")?.copy() as? NSSound
    }
}

/// Uno cada vez: el que avisa o el que se está probando.
@MainActor enum Ringer {
    private static var sound: NSSound?
    private static var ending: Task<Void, Never>?

    /// Se repite hasta pararlo, y como mucho esos segundos.
    static func play(_ tone: TimerSound, for seconds: Double) {
        stop()
        guard let new = tone.load() else { return }
        new.loops = true
        new.play()
        sound = new
        ending = Task {
            guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
            stop()
        }
    }
    static func stop() {
        ending?.cancel()
        sound?.stop()
        (ending, sound) = (nil, nil)
    }
}
