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

/// Fondo de toda la ventana: una imagen diminuta estirada. Un degradado en vivo reservaría memoria gráfica para toda la ventana.
struct Backdrop: View {
    @Environment(\.colorScheme) private var scheme
    let theme: Theme
    /// Cada sección gira los colores del tema.
    var turn = 0

    var body: some View {
        Group { if let image = Mesh.image(theme: theme, turn: turn % 3, scheme: scheme) { Image(decorative: image, scale: 1).resizable().interpolation(.high) } }
            .ignoresSafeArea().accessibilityHidden(true)
    }
}

private struct Mesh: View {
    let theme: Theme
    let turn: Int
    let isDark: Bool

    private struct Key: Hashable { let theme: Theme, turn: Int, scheme: ColorScheme }
    @MainActor private static var cache: [Key: CGImage] = [:]

    @MainActor static func image(theme: Theme, turn: Int, scheme: ColorScheme) -> CGImage? {
        let key = Key(theme: theme, turn: turn, scheme: scheme)
        if let image = cache[key] { return image }
        let mesh = Mesh(theme: theme, turn: turn, isDark: scheme == .dark).frame(width: 160, height: 120).environment(\.colorScheme, scheme)
        let image = ImageRenderer(content: mesh).cgImage
        cache[key] = image
        return image
    }

    var body: some View {
        let colors = theme.rings
        let tones = (0..<3).map { index in
            let color = colors[(index + turn) % 3]
            return isDark ? color.mix(with: .black, by: 0.4) : color.mix(with: .white, by: 0.62)
        }
        let base = isDark ? colors[turn].mix(with: Color(red: 0.05, green: 0.05, blue: 0.1), by: 0.8) : Color(red: 0.965, green: 0.972, blue: 0.985)
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.45, 0], [1, 0], [0, 0.55], [0.6, 0.42], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                     colors: [tones[0], tones[0].mix(with: tones[1], by: 0.5), tones[1],
                              tones[0].mix(with: base, by: 0.45), base.mix(with: tones[1], by: 0.35), tones[1].mix(with: base, by: 0.5),
                              base, base.mix(with: tones[2], by: 0.45), tones[2]])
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
    @Environment(Utilities.self) private var utilities
    @AppStorage("theme") private var theme = Theme.brisa
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @AppStorage("welcomed") private var welcomed = true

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
            Section("Desplazamiento") {
                Toggle("Invertir el desplazamiento", isOn: Bindable(utilities).reversesWheel)
                ScrollOptions()
            }
            Section {
                Toggle(isOn: $isDeveloper) {
                    Text("Opciones para programar")
                    Text("Simuladores, restos de Xcode, dependencias y proyectos.")
                }
                LabeledContent("¿Qué hace Brisa?") {
                    Button("Ver la bienvenida") {
                        welcomed = false
                        AppDelegate.openMainWindow?()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440).fixedSize(horizontal: false, vertical: true)
        .onChange(of: appearance) { appearance.apply() }
    }

    private func swatch(_ option: Theme) -> some View {
        Button { theme = option } label: {
            VStack(spacing: 8) {
                HStack(spacing: 5) { ForEach(0..<3) { Circle().fill(option.rings[$0].gradient).frame(width: 20, height: 20) } }
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background { Backdrop(theme: option).clipShape(.rect(cornerRadius: 12)) }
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
        SettingsLink { Label("Ajustes", systemImage: "gearshape.fill") }
            .buttonStyle(.borderless).padding(14).frame(maxWidth: .infinity, alignment: .leading)
    }
}
