import SwiftUI

enum Theme: String, CaseIterable, Identifiable {
    case brisa, oceano, lavanda, atardecer, bosque, grafito
    var id: Self { self }

    var title: String {
        switch self {
        case .brisa: "Brisa"
        case .oceano: "Océano"
        case .lavanda: "Lavanda"
        case .atardecer: "Atardecer"
        case .bosque: "Bosque"
        case .grafito: "Grafito"
        }
    }

    var accent: Color { rings[0] }

    /// Memoria, procesador y disco.
    var rings: [Color] {
        let teal = Color.dynamic(0x00907A, 0x00A888), blue = Color.dynamic(0x257DE0, 0x338CED)
        let violet = Color.dynamic(0x6A4CE2, 0x9887EF), orange = Color.dynamic(0xD9541E, 0xE76624)
        let magenta = Color.dynamic(0xD94C88, 0xE24D8B), green = Color.dynamic(0x008A17, 0x0A9A20)
        let yellow = Color.dynamic(0xD18F00, 0xD28E05)
        return switch self {
        case .brisa: [teal, blue, violet]
        case .oceano: [blue, teal, violet]
        case .lavanda: [violet, magenta, blue]
        case .atardecer: [orange, magenta, yellow]
        case .bosque: [green, yellow, teal]
        case .grafito: [.dynamic(0x5F6672, 0x8A93A1), .dynamic(0x7C8594, 0xA9B1BD), .dynamic(0x454B55, 0x6B7380)]
        }
    }
}

extension Theme {
    /// Cielo, arena y cielo, de arriba abajo.
    fileprivate func sky(isDark: Bool) -> [Color] {
        let light: [UInt32] = switch self {
        case .brisa: [0xA3D6CF, 0xEFE4D4, 0xAEDDE0]
        case .oceano: [0x9CC1E7, 0xEDDFD0, 0xA7CBF2]
        case .lavanda: [0xC0B4EA, 0xF0DFE4, 0xB9C3F2]
        case .atardecer: [0xF3BFA0, 0xF6E3CB, 0xEFB4BC]
        case .bosque: [0xA9CFA8, 0xEDE6CD, 0xB3D8BE]
        case .grafito: [0xC3C8D0, 0xECEAE7, 0xCCD2DA]
        }
        let night = Color(red: 0.055, green: 0.055, blue: 0.075)
        return zip(light, [0.58, 0.78, 0.64]).map { tone, depth in
            let color = Color.dynamic(tone, tone)
            return isDark ? color.mix(with: night, by: depth) : color
        }
    }
}

/// Fondo de toda la ventana: una imagen diminuta estirada. Un degradado en vivo reservaría memoria gráfica para toda la ventana.
struct Backdrop: View {
    @Environment(\.colorScheme) private var scheme
    let theme: Theme

    var body: some View {
        Group { if let image = Self.image(theme: theme, scheme: scheme) { Image(decorative: image, scale: 1).resizable().interpolation(.high) } }
            .ignoresSafeArea().accessibilityHidden(true)
    }

    private struct Key: Hashable { let theme: Theme, scheme: ColorScheme }
    @MainActor private static var cache: [Key: CGImage] = [:]

    @MainActor private static func image(theme: Theme, scheme: ColorScheme) -> CGImage? {
        let key = Key(theme: theme, scheme: scheme)
        if let image = cache[key] { return image }
        let sky = theme.sky(isDark: scheme == .dark)
        let gradient = LinearGradient(stops: [.init(color: sky[0], location: 0), .init(color: sky[1], location: 0.55), .init(color: sky[2], location: 1)],
                                      startPoint: .top, endPoint: .bottom)
        let image = ImageRenderer(content: gradient.frame(width: 8, height: 256)).cgImage
        cache[key] = image
        return image
    }
}

enum Appearance: String, CaseIterable {
    case system, light, dark
    var title: String {
        switch self {
        case .system: "Automático"
        case .light: "Claro"
        case .dark: "Oscuro"
        }
    }
    static var current: Appearance { UserDefaults.standard.string(forKey: "appearance").flatMap(Self.init) ?? .system }

    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension EnvironmentValues { @Entry var theme = Theme.brisa }

private struct Themed: ViewModifier {
    @AppStorage("theme") private var theme = Theme.brisa
    func body(content: Content) -> some View { content.environment(\.theme, theme).tint(theme.accent) }
}
extension View { func themed() -> some View { modifier(Themed()) } }
