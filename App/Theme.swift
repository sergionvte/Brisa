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
    let card: Color
    /// Relleno neutro sobre una tarjeta.
    let chip: Color
    /// Pista de anillos y selectores.
    let track: Color
    /// Acento suave y opaco, para lo elegido que lleva texto normal.
    let glow: Color
    /// Texto y dibujos encima de la ráfaga.
    let onAccent: Color
    /// Medidas de lo que conviene revisar: se distingue de la ráfaga sin ser un aviso.
    let review: Color
    /// Fondo liso de toda la ventana.
    let ground: Color
    /// El Mac en pequeño de «cómo se usa»: fondo de pantalla, ventana, su barra, los huecos y las líneas de texto.
    let wallTop: Color, wallBottom: Color, pane: Color, bar: Color, well: Color, line: Color

    fileprivate static let all = Dictionary(uniqueKeysWithValues: Theme.allCases.map { ($0, make($0)) })

    private struct Shades { let ground, card, chip, accent, onAccent, review: UInt32 }

    /// Los pares están comprobados: 4,5 o más en texto y 3 o más en dibujos, sobre fondo, tarjeta y relieve.
    private static func make(_ theme: Theme) -> ThemeColors {
        func shades(_ ground: UInt32, _ card: UInt32, _ chip: UInt32, _ accent: UInt32, _ review: UInt32) -> Shades {
            .init(ground: ground, card: card, chip: chip, accent: accent, onAccent: card == 0xFFFFFF ? card : ground, review: review)
        }
        let (day, night) = switch theme {
        case .brisa: (shades(0xCDE8E3, 0xFFFFFF, 0xE3F1EE, 0x006E62, 0x5B45C9), shades(0x0A2529, 0x12363B, 0x1D4A50, 0x5CE6D0, 0xC0B0FF))
        case .oceano: (shades(0xCFE0F4, 0xFFFFFF, 0xE6EFF9, 0x1557B0, 0x7A3FB8), shades(0x0B1D36, 0x14304F, 0x20456C, 0x7CC0FF, 0xD9B0FF))
        case .lavanda: (shades(0xDDD6F5, 0xFFFFFF, 0xEEEAFA, 0x5B3FD1, 0x96306F), shades(0x1A1433, 0x2A2149, 0x3C3163, 0xB9A8FF, 0xF5A6D6))
        case .atardecer: (shades(0xF7DCCB, 0xFFFFFF, 0xFBEDE4, 0xA83C0C, 0x6A45B5), shades(0x2B1511, 0x40231C, 0x59342A, 0xFF9E6E, 0xD3B8FF))
        case .bosque: (shades(0xD3E6D0, 0xFFFFFF, 0xE7F1E5, 0x1B6B2B, 0x5B45C9), shades(0x0F2314, 0x1A3520, 0x28492F, 0x7FDD8C, 0xC9B6FF))
        case .grafito: (shades(0xDCE0E5, 0xFFFFFF, 0xEDEFF2, 0x454C58, 0x5B45C9), shades(0x17191D, 0x24272C, 0x363A41, 0xC3CBD6, 0xC0B0FF))
        }
        func mix(_ base: UInt32, _ top: UInt32, _ amount: Double) -> UInt32 {
            [16, 8, 0].reduce(0) { result, shift in
                let a = Double(base >> shift & 255), b = Double(top >> shift & 255)
                return result | UInt32((a + (b - a) * amount).rounded()) << shift
            }
        }
        func both(_ path: KeyPath<Shades, UInt32>) -> Color { .dynamic(day[keyPath: path], night[keyPath: path]) }
        return ThemeColors(accent: both(\.accent), card: both(\.card), chip: both(\.chip), track: .dynamic(day.chip, night.ground),
                           glow: .dynamic(mix(day.card, day.accent, 0.18), mix(night.card, night.accent, 0.2)),
                           onAccent: both(\.onAccent), review: both(\.review), ground: both(\.ground),
                           // El acento de día es el color más vivo del tema: de noche, el fondo de pantalla lo lleva casi entero.
                           wallTop: .dynamic(mix(day.accent, 0xFFFFFF, 0.42), mix(day.accent, 0, 0.12)), wallBottom: .dynamic(mix(day.accent, 0xFFFFFF, 0.64), mix(day.accent, 0xFFFFFF, 0.18)),
                           pane: .dynamic(mix(0xFFFFFF, day.accent, 0.03), mix(night.ground, day.accent, 0.3)), bar: .dynamic(mix(0xFFFFFF, day.accent, 0.17), mix(night.ground, day.accent, 0.1)),
                           well: .dynamic(mix(0xFFFFFF, day.accent, 0.11), mix(night.ground, 0, 0.12)), line: .dynamic(mix(0xFFFFFF, day.accent, 0.62), mix(0xFFFFFF, night.accent, 0.4)))
    }
}

/// Fondo de toda la ventana: un color liso, que no necesita guardar ninguna imagen.
struct Backdrop: View {
    let theme: Theme
    var body: some View { theme.ground.ignoresSafeArea().accessibilityHidden(true) }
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
    func body(content: Content) -> some View { content.environment(\.theme, theme).tint(theme.accent).toggleStyle(.gustCheckbox).foregroundStyle(Palette.ink) }
}
/// Las hojas y los popovers no siempre heredan el tema: también la llevan.
extension View { func themed() -> some View { modifier(Themed()) } }
