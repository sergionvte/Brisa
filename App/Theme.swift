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

    /// Velo de color muy suave detrás del contenido.
    var wash: some View {
        LinearGradient(colors: [accent.opacity(0.14), accent.opacity(0.02)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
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

struct SettingsView: View {
    @AppStorage("theme") private var theme = Theme.brisa
    @AppStorage("appearance") private var appearance = Appearance.system

    var body: some View {
        Form {
            Section("Tema") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
                    ForEach(Theme.allCases) { swatch($0) }
                }
                .padding(.vertical, 6)
            }
            Section {
                Picker("Aspecto", selection: $appearance) { ForEach(Appearance.allCases, id: \.self) { Text($0.title) } }.pickerStyle(.segmented)
                LoginToggle()
            }
        }
        .formStyle(.grouped)
        .frame(width: 440).fixedSize(horizontal: false, vertical: true)
        .onChange(of: appearance) { appearance.apply() }
    }

    private func swatch(_ option: Theme) -> some View {
        Button { theme = option } label: {
            VStack(spacing: 8) {
                HStack(spacing: 5) { ForEach(0..<3) { Circle().fill(option.rings[$0]).frame(width: 20, height: 20) } }
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(option.accent.opacity(0.14), in: .rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(option.accent, lineWidth: option == theme ? 2.5 : 0) }
                Text(option.title).font(.callout.weight(option == theme ? .semibold : .regular))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(option == theme ? .isSelected : [])
    }
}

struct SidebarFooter: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LoginToggle()
            SettingsLink { Label("Temas y ajustes", systemImage: "paintpalette") }.buttonStyle(.borderless)
        }
        .padding(14)
    }
}
