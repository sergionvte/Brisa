import SwiftUI

/// Una sección más de la ventana, con el mismo aspecto que las otras.
struct SettingsView: View {
    @Environment(Utilities.self) private var utilities
    @AppStorage("theme") private var theme = Theme.brisa
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @State private var scrollLingers = false

    var body: some View {
        Page {
            PageHeader(title: String(localized: "Ajustes"))
        } content: {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Tema").lettering(.strong)
                    HStack(spacing: 12) { ForEach(Theme.allCases) { swatch($0) } }
                }
                SettingRow(String(localized: "Aspecto")) { Segments(title: String(localized: "Aspecto"), options: Appearance.allCases, selection: $appearance) { $0.title } }
                LoginToggle()
                VStack(alignment: .leading, spacing: 12) {
                    SettingRow(String(localized: "Invertir el desplazamiento")) {
                        bigSwitch(String(localized: "Invertir el desplazamiento"), utilities.master(\.reversesWheel, lingers: $scrollLingers))
                    }
                    if utilities.reversesWheel || scrollLingers { ScrollOptions(lingers: $scrollLingers) }
                    if utilities.reversesWheel { PermissionNotice() }
                }
                SettingRow(String(localized: "Opciones para programar"), String(localized: "Simuladores, restos de Xcode, dependencias y proyectos.")) { bigSwitch(String(localized: "Opciones para programar"), $isDeveloper) }
            }
            .card()
        }
        .onChange(of: appearance) { appearance.apply() }
    }

    private func bigSwitch(_ title: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch)
    }

    private func swatch(_ option: Theme) -> some View {
        let isChosen = option == theme
        return Button { theme = option } label: {
            VStack(spacing: 8) {
                Circle().fill(option.accent).frame(width: 20, height: 20)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background { Backdrop(theme: option).clipShape(.rect(cornerRadius: 10, style: .continuous)) }
                    .overlay { if isChosen { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.ink, lineWidth: 2) } }
                Text(option.title).fontWeight(isChosen ? .semibold : .regular).lineLimit(1)
            }
        }
        .buttonStyle(BareStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// Título y explicación a la izquierda, control a la derecha.
struct SettingRow<Control: View>: View {
    private let title: String
    private let text: String?
    private let control: Control

    init(_ title: String, _ text: String? = nil, @ViewBuilder control: () -> Control) {
        (self.title, self.text, self.control) = (title, text, control())
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lettering(.strong)
                if let text { Text(text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            control
        }
    }
}
