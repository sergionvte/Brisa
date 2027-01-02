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

    var url: URL? { self == .none ? nil : URL(filePath: "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/\(file).m4r") }
}
