import SwiftUI

/// Una sección más de la ventana, con el mismo aspecto que las otras.
struct SettingsView: View {
    @AppStorage("theme") private var theme = Theme.brisa
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false

    var body: some View {
        Page {
            PageHeader(title: String(localized: "Ajustes"))
        } content: {
            Block(String(localized: "Aspecto")) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Tema").lettering(.strong)
                        HStack(spacing: 12) { ForEach(Theme.allCases) { swatch($0) } }
                    }
                    .padding(8)
                    SettingRow(String(localized: "Claro u oscuro")) { Segments(title: String(localized: "Claro u oscuro"), options: Appearance.allCases, selection: $appearance) { $0.title } }
                }
                .rowsCard()
            }
            Block(String(localized: "Brisa en tu Mac")) {
                VStack(spacing: 0) {
                    LoginToggle()
                    SettingRow(String(localized: "Opciones para programar"), String(localized: "Simuladores, restos de Xcode, dependencias y proyectos.")) {
                        Toggle("Opciones para programar", isOn: $isDeveloper).labelsHidden().toggleStyle(.switch)
                    }
                    UpdatesRow()
                }
                .rowsCard()
            }
        }
        .onChange(of: appearance) { appearance.apply() }
    }

    private func swatch(_ option: Theme) -> some View {
        let isChosen = option == theme
        return Button { theme = option } label: {
            VStack(spacing: 8) {
                Circle().fill(option.accent).frame(width: 20, height: 20)
                    .frame(maxWidth: .infinity).frame(height: 60)
                    .background { Backdrop(theme: option).clipShape(.rect(cornerRadius: 12, style: .continuous)) }
                    .overlay { if isChosen { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(option.accent, lineWidth: 2) } }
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
        .padding(.horizontal, 8).frame(minHeight: text == nil ? 44 : 56)
    }
}
