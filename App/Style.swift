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
    /// Para las listas estrechas.
    var shortTitle: String {
        switch self {
        case .caches: "Cachés"
        case .temporary: "De paso"
        case .logs: "Registros"
        case .xcode: "Xcode"
        case .simulators: "Simuladores"
        case .runtimes: "Sistemas"
        case .orphans: "Restos de apps"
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

/// Tinta cálida sobre tarjetas lisas; el color queda para el fondo y los datos.
enum Palette {
    static let ink = Color.dynamic(0x1A1615, 0xF4F0ED)
    /// Texto secundario directamente sobre el fondo de color.
    static let soft = Color.dynamic(0x453F3D, 0xC9C2BD)
    static let card = Color.dynamic(0xFFFFFF, 0x201F22)
    /// Relleno neutro de los iconos y las etiquetas.
    static let chip = Color.dynamic(0xF1EDE9, 0x323035)
    static let line = ink.opacity(0.09)
    static let danger = Color.dynamic(0xB3261E, 0xF2857D)
}

extension View {
    /// Tarjeta lisa y opaca. Sin sombra a propósito: se guardaría como una imagen del tamaño de cada tarjeta.
    func panel(radius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(Palette.card, in: shape).overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
    }
    func card(padding: CGFloat = 20) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
    /// Lista dentro de una tarjeta.
    func listPanel() -> some View {
        padding(.vertical, 6).panel().clipShape(.rect(cornerRadius: 22, style: .continuous))
    }
    /// Página con titular fijo y una lista debajo. Declara un alto mínimo de cero: si no, el titular pediría el que necesitaría
    /// en una columna estrechísima y la ventana crecería más que la pantalla.
    func listPage(bottom: CGFloat) -> some View {
        padding(.horizontal, 24).padding(.top, 10).padding(.bottom, bottom)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
    }
    /// Cifras y titulares: letra del sistema, apretada como en un titular.
    func headline(_ size: CGFloat) -> some View {
        font(.system(size: size, weight: .semibold)).tracking(-size * 0.025).monospacedDigit()
    }
}

struct Hairline: View { var body: some View { Rectangle().fill(Palette.line).frame(height: 1).accessibilityHidden(true) } }

/// Botones en píldora: el principal, de tinta; los demás, de contorno.
struct PillStyle: ButtonStyle {
    var isPrimary = false
    @Environment(\.controlSize) private var size
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    private var metrics: (height: CGFloat, padding: CGFloat, font: Font) {
        switch size {
        case .mini, .small: (24, 10, .callout)
        case .large: (36, 16, .body.weight(.medium))
        case .extraLarge: (42, 20, .body.weight(.medium))
        default: (28, 13, .callout.weight(.medium))
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let isDanger = configuration.role == .destructive, fill = isDanger ? Palette.danger : Palette.ink
        configuration.label
            .font(metrics.font).lineLimit(1)
            .padding(.horizontal, metrics.padding).frame(minHeight: metrics.height)
            .foregroundStyle(isPrimary ? Palette.card : fill)
            .background(isPrimary ? fill : Palette.card.opacity(0.55), in: .capsule)
            .overlay { if !isPrimary { Capsule().strokeBorder(Palette.ink.opacity(isHovering ? 0.32 : 0.16)) } }
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : isPrimary && isHovering ? 0.88 : 1)
            .contentShape(.capsule)
            .onHover { isHovering = $0 }
    }
}
extension ButtonStyle where Self == PillStyle {
    static var pill: PillStyle { PillStyle() }
    static var primaryPill: PillStyle { PillStyle(isPrimary: true) }
}

/// Botón redondo solo con icono.
struct RoundStyle: ButtonStyle {
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly).foregroundStyle(Palette.ink)
            .frame(width: 30, height: 30)
            .background(Palette.card, in: .circle)
            .overlay { Circle().strokeBorder(Palette.ink.opacity(isHovering ? 0.32 : 0.12)) }
            .opacity(configuration.isPressed ? 0.7 : 1).contentShape(.circle)
            .onHover { isHovering = $0 }
    }
}

/// Icono en un círculo neutro. Con `isOn`, en tinta.
struct Glyph: View {
    let icon: BrisaIcon
    var size: CGFloat = 38
    var isOn = false

    var body: some View {
        IconView(icon: icon, size: size * 0.52).foregroundStyle(isOn ? Palette.card : Palette.ink)
            .frame(width: size, height: size)
            .background(isOn ? Palette.ink : Palette.chip, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Etiqueta de estado con el color del dato.
struct Badge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text).font(.caption.weight(.medium)).lineLimit(1).foregroundStyle(Palette.ink)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(color.opacity(0.16), in: .capsule)
            .overlay { Capsule().strokeBorder(color.opacity(0.55)) }
    }
}

/// Rótulo pequeño en mayúsculas encima de un titular.
struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text).textCase(.uppercase).font(.caption.weight(.semibold)).tracking(0.9).foregroundStyle(Palette.soft)
    }
}

/// Cabecera común: dónde estás, qué hay y qué va a pasar.
struct PageHeader<Trailing: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: eyebrow)
                Text(title).headline(32).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.title3).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
    }
}
extension PageHeader where Trailing == EmptyView {
    init(eyebrow: String, title: String, subtitle: String) { self.init(eyebrow: eyebrow, title: title, subtitle: subtitle) { EmptyView() } }
}
