import Foundation

/// El idioma de Brisa. Se guarda donde lo hace macOS en Ajustes del Sistema → Idioma y región → Aplicaciones, así que los dos sitios dicen lo mismo.
enum Language: String, CaseIterable {
    case system, es, en

    static let key = "AppleLanguages"

    /// `saved`: lo que tiene guardado la app, no el sistema. "es-MX" también es español.
    init(saved: [String]?) {
        let code = saved?.first.flatMap { Locale(identifier: $0).language.languageCode?.identifier }
        self = code.flatMap(Self.init) ?? .system
    }

    var saved: [String]? { self == .system ? nil : [rawValue] }

    /// En qué idioma se vería al abrir. `system`: los del Mac, por orden.
    func shown(system: [String]) -> String {
        Bundle.preferredLocalizations(from: ["es", "en"], forPreferences: saved ?? system).first ?? "es"
    }
}
