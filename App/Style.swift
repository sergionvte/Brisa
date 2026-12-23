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
        case .caches: "Cachés"
        case .temporary: "Temporales"
        case .logs: "Registros"
        case .xcode: "Restos de Xcode"
        case .simulators: "Simuladores"
        case .trash: "Papelera"
        }
    }
    var symbol: String {
        switch self {
        case .caches: "shippingbox"
        case .temporary: "clock.arrow.circlepath"
        case .logs: "doc.text"
        case .xcode: "hammer"
        case .simulators: "iphone"
        case .trash: "trash"
        }
    }
    var note: String {
        switch self {
        case .temporary: "Archivos de paso que nadie ha tocado en 3 días."
        case .caches: "Las apps las vuelven a crear cuando las necesitan."
        case .logs: "Historial de funcionamiento de las apps."
        case .xcode: "Xcode los regenera al compilar, salvo las versiones archivadas."
        case .simulators: "Se borran del todo, con las apps y datos que tengan dentro."
        case .trash: "Se borra del todo."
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

extension View {
    func card() -> some View {
        padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: .rect(cornerRadius: 18))
    }
}

struct RingGauge: View {
    let title: String
    let value: Double
    let color: Color
    let caption: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().stroke(color.opacity(0.16), lineWidth: 14)
                Circle().trim(from: 0, to: min(max(value, 0), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .font(.title.weight(.semibold)).monospacedDigit()
            }
            .frame(width: 124, height: 124)
            VStack(spacing: 2) {
                Text(title).font(.headline)
                Text(caption).font(.callout).foregroundStyle(.secondary)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: value)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value.formatted(.percent.precision(.fractionLength(0)))), \(caption)")
    }
}
