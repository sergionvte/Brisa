import SwiftUI

/// Una sección más de la ventana, con el mismo aspecto que las otras.
struct SettingsView: View {
    @Environment(Utilities.self) private var utilities
    @AppStorage("theme") private var theme = Theme.brisa
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @AppStorage("welcomed") private var welcomed = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Ajustes", subtitle: "Cómo se ve Brisa y cómo arranca.", icon: .settings, color: theme.accent)
                VStack(alignment: .leading, spacing: 16) {
                    Text("Tema").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 14) { ForEach(Theme.allCases) { swatch($0) } }
                    row("Aspecto") {
                        Picker("Aspecto", selection: $appearance) { ForEach(Appearance.allCases, id: \.self) { Text($0.title) } }
                            .pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                }
                .card()
                LoginToggle().card()
                VStack(alignment: .leading, spacing: 12) {
                    row("Invertir el desplazamiento") { bigSwitch("Invertir el desplazamiento", Bindable(utilities).reversesWheel) }
                    ScrollOptions()
                }
                .card()
                row("Opciones para programar", "Simuladores, restos de Xcode, dependencias y proyectos.") { bigSwitch("Opciones para programar", $isDeveloper) }.card()
                row("¿Qué hace Brisa?") { Button("Ver la bienvenida") { welcomed = false }.buttonStyle(.glass) }.card()
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 24)
        }
        .onChange(of: appearance) { appearance.apply() }
    }

    private func bigSwitch(_ title: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch)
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

/// Título y explicación a la izquierda, control a la derecha.
@MainActor private func row(_ title: String, _ text: String? = nil, @ViewBuilder control: () -> some View) -> some View {
    HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            if let text { Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        Spacer(minLength: 12)
        control()
    }
}

struct SidebarFooter: View {
    @Environment(\.theme) private var theme
    @Binding var section: AppSection

    var body: some View {
        let isSelected = section == .settings
        Button { section = .settings } label: {
            Label { Text(AppSection.settings.title) } icon: {
                IconView(icon: .settings, size: 22).foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(theme.accent))
            }
            .font(.title3).padding(.vertical, 7).padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(isSelected ? 0.1 : 0), in: .rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).padding(10)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
