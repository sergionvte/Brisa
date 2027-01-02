import SwiftUI

/// Una sección más de la ventana, con el mismo aspecto que las otras.
struct SettingsView: View {
    @AppStorage("theme") private var theme = Theme.brisa
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @AppStorage(MenuBarIcon.warnsKey) private var iconWarns = true

    var body: some View {
        Page(alignment: .leading) {
            PageHeader(title: String(localized: "Ajustes"))
        } content: {
            Block(String(localized: "Tema")) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) { ForEach(Theme.allCases) { option in ThemeSwatch(option: option, isChosen: option == theme) { theme = option } } }.padding(.horizontal, 8)
                    SettingRow(String(localized: "Claro u oscuro")) { Segments(title: String(localized: "Claro u oscuro"), options: Appearance.allCases, selection: $appearance) { $0.title } }
                }
                .rowsCard()
            }
            Block(String(localized: "Brisa en tu Mac")) {
                VStack(spacing: 0) {
                    LanguageRow()
                    LoginToggle()
                    SettingRow(String(localized: "Icono de la barra de menús"), iconWarns ? String(localized: "Cambia al de aviso cuando la memoria va justa.") : String(localized: "No avisa de la memoria.")) {
                        Segments(title: String(localized: "Icono de la barra de menús"), options: [true, false], selection: $iconWarns) { $0 ? String(localized: "Con aviso") : String(localized: "Fijo") }
                    }
                    SettingRow(String(localized: "Opciones para programar"), String(localized: "Simuladores, restos de Xcode, dependencias y proyectos.")) {
                        Toggle("Opciones para programar", isOn: $isDeveloper).labelsHidden().toggleStyle(.gust)
                    }
                    UpdatesRow()
                    SettingRow(String(localized: "Soporte"), Support.address) {
                        Button("Escribir a soporte") { Support.write() }.buttonStyle(.pill)
                    }
                }
                .rowsCard()
            }
        }
        .onChange(of: appearance) { appearance.apply() }
    }
}

/// Abre un correo nuevo en la app que use la persona. El asunto lleva las versiones, que es lo primero que hace falta saber; nada más, y se ve antes de enviarlo.
@MainActor enum Support {
    static let address = "brisa.support@icloud.com"
    static func write() {
        let system = ProcessInfo.processInfo.operatingSystemVersion, version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        var mail = URLComponents()
        (mail.scheme, mail.path) = ("mailto", address)
        mail.queryItems = [URLQueryItem(name: "subject", value: "Brisa \(version), macOS \(system.majorVersion).\(system.minorVersion)")]
        if let url = mail.url { NSWorkspace.shared.open(url) }
    }
}

/// Cada tema con su racha. Al elegirlo, se vuelve a dibujar una vez.
private struct ThemeSwatch: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let option: Theme
    let isChosen: Bool
    let choose: () -> Void
    @State private var turn = 1.0
    @State private var wave = 0.0

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 8) {
                Gust(turn: turn, lineWidth: 6, radius: 10, wave: wave).fill(option.accent).frame(width: 56, height: 26)
                    .frame(maxWidth: .infinity).frame(height: 64)
                    .background(option.ground, in: .rect(cornerRadius: 14, style: .continuous))
                    .padding(4).overlay { if isChosen { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(option.accent, lineWidth: 2.5) } }
                Text(option.title).fontWeight(isChosen ? .semibold : .regular).lineLimit(1)
            }
        }
        .buttonStyle(BareStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .onChange(of: isChosen) { if isChosen && !reduceMotion { withAnimation(.gust(1.1)) { turn += 2 } } }
        .onHover { if $0 { ripple($wave, reduceMotion: reduceMotion) } }
    }
}

/// macOS elige los textos al abrir la app: el cambio se ve al volver a abrirla, y cuándo lo decide la persona.
private struct LanguageRow: View {
    @State private var language = Language(saved: UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[Language.key] as? [String])
    private let updates = Updates.shared

    private var isPending: Bool {
        let system = CFPreferencesCopyValue(Language.key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
        return language.shown(system: system ?? []) != Bundle.main.preferredLocalizations.first
    }

    var body: some View {
        let isPending = isPending
        SettingRow(String(localized: "Idioma"), isPending ? String(localized: "Se verá al volver a abrir Brisa.") : nil) {
            HStack(spacing: 10) {
                if isPending { Button("Reabrir") { try? updates.reopen(Bundle.main.bundleURL) }.buttonStyle(.pill).disabled(updates.isAppWorking) }
                Segments(title: String(localized: "Idioma"), options: Language.allCases, selection: $language) {
                    // Cada uno en su idioma: quien no entienda el actual tiene que poder encontrar el suyo.
                    switch $0 { case .system: String(localized: "Automático"); case .es: "Español"; case .en: "English" }
                }
            }
        }
        .onChange(of: language) {
            if let saved = language.saved { UserDefaults.standard.set(saved, forKey: Language.key) } else { UserDefaults.standard.removeObject(forKey: Language.key) }
        }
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
            // Lo que se encoge es la explicación, nunca el control.
            control.fixedSize()
        }
        .padding(.horizontal, 8).frame(minHeight: text == nil ? 44 : 56)
    }
}
