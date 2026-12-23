import SwiftUI

extension Color {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) {
            color($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

extension CleanupCategory {
    var title: String {
        switch self {
        case .caches: "Archivos que las apps recrean"
        case .temporary: "Archivos de paso"
        case .logs: "Registros"
        case .xcode: "Restos de Xcode"
        case .simulators: "Simuladores"
        case .runtimes: "Sistemas de simulador"
        case .orphans: "Restos de apps que ya no tienes"
        case .trash: "Papelera"
        }
    }
    var icon: BrisaIcon {
        switch self {
        case .caches: .caches
        case .temporary: .temporary
        case .logs: .logs
        case .xcode: .hammer
        case .simulators: .phone
        case .runtimes: .layers
        case .orphans: .leftovers
        case .trash: .trash
        }
    }
    var note: String {
        switch self {
        case .caches: "También llamados cachés. Sirven para ir más rápido y vuelven a crearse solos."
        case .temporary: "Se usaron un momento y nadie los ha tocado en 3 días."
        case .logs: "Notas que dejan las apps sobre su funcionamiento."
        case .xcode: "Xcode los regenera al compilar, salvo las versiones archivadas."
        case .simulators: "Se borran del todo, con las apps y datos que tengan dentro."
        case .runtimes: "Versiones de iOS y watchOS que descargó Xcode."
        case .orphans: "Datos de apps que ya no encuentro en tu Mac."
        case .trash: "Se vacía del todo y no se puede recuperar."
        }
    }
    /// Solo le interesan a quien programa.
    var isForDevelopers: Bool { self == .xcode || self == .simulators || self == .runtimes }
    /// Aviso visible en la tarjeta antes de marcar nada.
    var caution: String? {
        switch self {
        case .runtimes: "Cuidado: sus simuladores dejarán de funcionar hasta que vuelvas a descargar el sistema en Xcode."
        case .orphans: "Cuidado: puede haber datos tuyos, como partidas guardadas o bases de datos. Revisa cada uno."
        default: nil
        }
    }
    /// Paleta categórica validada para daltonismo; el orden es fijo.
    var color: Color {
        switch self {
        case .simulators: .dynamic(0x257DE0, 0x338CED)
        case .caches: .dynamic(0xF47230, 0xE76624)
        case .xcode: .dynamic(0x00B894, 0x00A888)
        case .logs: .dynamic(0xF2A600, 0xD28E05)
        case .trash: .dynamic(0xEE7FAC, 0xE24D8B)
        case .orphans: .dynamic(0x6A4CE2, 0x9887EF)
        case .runtimes: .dynamic(0xEC4647, 0xEB6263)
        case .temporary: .dynamic(0x008A17, 0x0AAC23)
        }
    }
}

extension MemorySnapshot.Pressure {
    var title: String {
        switch self {
        case .normal: "Va desahogada"
        case .warning: "Va justa"
        case .critical: "Está al límite"
        }
    }
    var symbol: String {
        switch self {
        case .normal: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        }
    }
    var color: Color {
        switch self {
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        }
    }
}

extension Int64 { var asSize: String { formatted(.byteCount(style: .file, spellsOutZero: false)) } }
extension UInt64 { var asMemory: String { Int64(clamping: self).formatted(.byteCount(style: .memory, spellsOutZero: false)) } }

/// "1 carpeta", "3 carpetas".
func counted(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }

/// Placa translúcida sobre el fondo de color. Es un relleno plano: desenfocar en directo gasta mucho más.
private struct Panel: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous), isDark = scheme == .dark
        content
            .background(.white.opacity(isDark ? 0.08 : 0.62), in: shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(isDark ? 0.22 : 0.9), .white.opacity(isDark ? 0.04 : 0.3)],
                                                  startPoint: .top, endPoint: .bottom)).allowsHitTesting(false)
            }
    }
}

extension View {
    func panel(radius: CGFloat = 20) -> some View { modifier(Panel(radius: radius)) }
    func card(padding: CGFloat = 18) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
}

/// Icono con volumen, como los de Ajustes del Sistema.
struct Glyph: View {
    let icon: BrisaIcon
    let color: Color
    var size: CGFloat = 36

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        IconView(icon: icon, size: size * 0.6).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [color.mix(with: .white, by: 0.28), color.mix(with: .black, by: 0.14)], startPoint: .top, endPoint: .bottom), in: shape)
            .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)) }
            .accessibilityHidden(true)
    }
}

/// Cabecera común: qué es esta pantalla y qué va a pasar.
struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    let icon: BrisaIcon
    let color: Color
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 16) {
            Glyph(icon: icon, color: color, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
                Text(subtitle).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing
        }
        .accessibilityElement(children: .contain)
    }
}
extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String, icon: BrisaIcon, color: Color) {
        self.init(title: title, subtitle: subtitle, icon: icon, color: color) { EmptyView() }
    }
}
