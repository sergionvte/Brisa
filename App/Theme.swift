import SwiftUI

@dynamicMemberLookup
enum Theme: String, CaseIterable, Identifiable {
    case brisa, oceano, lavanda, atardecer, bosque, grafito
    var id: Self { self }

    var title: String {
        switch self {
        case .brisa: "Brisa"
        case .oceano: String(localized: "Océano")
        case .lavanda: String(localized: "Lavanda")
        case .atardecer: String(localized: "Atardecer")
        case .bosque: String(localized: "Bosque")
        case .grafito: String(localized: "Grafito")
        }
    }

    subscript<Value>(dynamicMember path: KeyPath<ThemeColors, Value>) -> Value { ThemeColors.all[self]![keyPath: path] }
}

/// Colores que cambian con el tema. Se crean una vez: dos `NSColor` dinámicos nunca son iguales y obligarían a redibujar.
struct ThemeColors: Sendable {
    /// Lo encendido o medido.
    let accent: Color
    /// Interruptores y casillas.
    let tint: Color
    let card: Color
    /// Relleno neutro sobre una tarjeta.
    let chip: Color
    /// Pista de anillos y selectores.
    let track: Color
    /// Acento suave y opaco, para el icono de lo que está encendido.
    let glow: Color
    fileprivate let day: [Color]
    fileprivate let night: [Color]

    fileprivate static let all = Dictionary(uniqueKeysWithValues: Theme.allCases.map { ($0, make($0)) })

    private static func make(_ theme: Theme) -> ThemeColors {
        // Acento, fondo de arriba abajo, tarjeta e iconos; primero en claro y después en oscuro.
        let (accent, day, darkAccent, night, card, chip): (UInt32, [UInt32], UInt32, [UInt32], UInt32, UInt32) = switch theme {
        case .brisa: (0x00907A, [0xBFE3DD, 0xEBE3D6], 0x00A888, [0x12332F, 0x0D1517], 0x1D3835, 0x2C4A46)
        case .oceano: (0x257DE0, [0xBDD6F0, 0xEADFD3], 0x338CED, [0x14294A, 0x0D131D], 0x1D3050, 0x2C4166)
        case .lavanda: (0x6A4CE2, [0xD5CCF2, 0xEFE2E4], 0x9887EF, [0x2A2150, 0x13101F], 0x322A55, 0x443B6B)
        case .atardecer: (0xD9541E, [0xF7D3BD, 0xF3E4D0], 0xE76624, [0x45221A, 0x1B1210], 0x472B24, 0x5C3B32)
        case .bosque: (0x008A17, [0xC6DFC5, 0xE9E3CF], 0x0A9A20, [0x17331C, 0x0E1510], 0x213925, 0x304C35)
        case .grafito: (0x5F6672, [0xD5D9DF, 0xE6E3DF], 0x8A93A1, [0x282B31, 0x131417], 0x2E3138, 0x40444D)
        }
        func mix(_ base: UInt32, _ top: UInt32, _ amount: Double) -> UInt32 {
            [16, 8, 0].reduce(0) { result, shift in
                let a = Double(base >> shift & 255), b = Double(top >> shift & 255)
                return result | UInt32((a + (b - a) * amount).rounded()) << shift
            }
        }
        return ThemeColors(accent: .dynamic(accent, darkAccent),
                           // La marca blanca de una casilla necesita más contraste que el lavanda claro.
                           tint: .dynamic(accent, theme == .lavanda ? 0x8E7CEB : darkAccent),
                           card: .dynamic(0xFFFFFF, card), chip: .dynamic(0xF1EDE9, chip), track: .dynamic(0xF1EDE9, night[1]),
                           glow: .dynamic(mix(0xFFFFFF, accent, 0.2), mix(card, darkAccent, 0.3)),
                           day: day.map { .dynamic($0, $0) }, night: night.map { .dynamic($0, $0) })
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
        let gradient = LinearGradient(colors: scheme == .dark ? theme.night : theme.day, startPoint: .top, endPoint: .bottom)
        let image = ImageRenderer(content: gradient.frame(width: 8, height: 256)).cgImage
        cache[key] = image
        return image
    }
}

enum Appearance: String, CaseIterable {
    case system, light, dark
    var title: String {
        switch self {
        case .system: String(localized: "Automático")
        case .light: String(localized: "Claro")
        case .dark: String(localized: "Oscuro")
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
    func body(content: Content) -> some View { content.environment(\.theme, theme).tint(theme.tint).foregroundStyle(Palette.ink) }
}
/// Las hojas y los popovers no siempre heredan el tema: también la llevan.
extension View { func themed() -> some View { modifier(Themed()) } }
