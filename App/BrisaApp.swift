import SwiftUI

@main
struct BrisaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    private let model = AppModel.shared
    private let monitor = Monitor.shared
    private let utilities = Utilities.shared

    var body: some Scene {
        Window("Brisa", id: "main") {
            WindowContent().environment(model).environment(monitor).environment(utilities).themed()
        }
        .defaultSize(width: 1000, height: 720)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Ajustes…") { AppDelegate.open(.settings) }.keyboardShortcut(",")
            }
            CommandGroup(after: .appInfo) {
                Button("Buscar actualizaciones…") {
                    AppDelegate.open(.settings)
                    Updates.shared.check()
                }
            }
            CommandGroup(replacing: .help) {
                Button("Bienvenida a Brisa") {
                    UserDefaults.standard.set(false, forKey: "welcomed")
                    AppDelegate.open(nil)
                }
            }
            CommandMenu("Ir") {
                ForEach(Array(AppSection.main.enumerated()), id: \.element) { index, section in
                    Button(section.title) { Place(section).save() }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
        }
        // La abre MenuBarIcon, que sabe si la app arrancó con la sesión.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        MenuBarExtra {
            MenuBarView().environment(model).environment(monitor).environment(utilities).themed()
        } label: {
            MenuBarIcon().environment(monitor).environment(utilities)
        }
        .menuBarExtraStyle(.window)
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case home, clean, organize, apps, tools, settings
    var id: Self { self }
    /// Las de la lista; Ajustes va aparte, abajo.
    static let main = allCases.filter { $0 != .settings }
    var title: String {
        switch self {
        case .home: String(localized: "Inicio")
        case .clean: String(localized: "Limpiar")
        case .organize: String(localized: "Organizar")
        case .apps: String(localized: "Apps")
        case .tools: String(localized: "Utilidades")
        case .settings: String(localized: "Ajustes")
        }
    }
    var icon: BrisaIcon {
        switch self {
        case .home: .home
        case .clean: .clean
        case .organize: .organize
        case .apps: .apps
        case .tools: .tools
        case .settings: .settings
        }
    }
}

/// Lo que enseña la ventana: una sección o, dentro de Utilidades, la pantalla de una de ellas.
@MainActor struct Place: Hashable {
    static let utilityKey = "utility"
    let section: AppSection
    let utility: Utility?
    init(_ section: AppSection, _ utility: Utility? = nil) { (self.section, self.utility) = (section, section == .tools ? utility : nil) }

    /// En el orden del menú lateral.
    static let all = AppSection.allCases.flatMap { section in [Place(section)] + (section == .tools ? Utility.allCases.map { Place(.tools, $0) } : []) }

    func save() {
        UserDefaults.standard.set(utility?.rawValue ?? "", forKey: Self.utilityKey)
        UserDefaults.standard.set(section.rawValue, forKey: "section")
    }
}

enum CleanTab: String { case system, development }
enum AppsTab: String { case open, installed }

/// Las pestañas viven en la barra de herramientas para no sumar secciones.
struct CleanSection: View {
    @AppStorage("cleanTab") private var tab = CleanTab.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    var body: some View {
        Group { if tab == .system || !isDeveloper { CleanupView() } else { DevelopView() } }
            .toolbar {
                if isDeveloper {
                    ToolbarItem(placement: .principal) {
                        Picker("Qué limpiar", selection: $tab) {
                            Text("Mac").tag(CleanTab.system)
                            Text("Proyectos").tag(CleanTab.development)
                        }.pickerStyle(.segmented)
                    }
                }
            }
    }
}

struct AppsSection: View {
    @AppStorage("appsTab") private var tab = AppsTab.open
    var body: some View {
        Group { if tab == .open { MemoryView() } else { AppsView() } }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Qué apps ver", selection: $tab) {
                        Text("Abiertas").tag(AppsTab.open)
                        Text("Instaladas").tag(AppsTab.installed)
                    }.pickerStyle(.segmented)
                }
            }
            .onChange(of: tab) { AppDelegate.updateMonitor() }
    }
}

/// Con la ventana cerrada no se guarda la interfaz en memoria.
private struct WindowContent: View {
    var body: some View {
        if WindowState.shared.isInUse { RootView() } else { Color.clear.frame(minWidth: 860, minHeight: 600) }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @AppStorage("section") private var section = AppSection.home
    @AppStorage(Place.utilityKey) private var utility = ""
    @AppStorage("welcomed") private var welcomed = false
    @AppStorage(DeveloperTools.key) private var isDeveloper = false

    private var place: Place { Place(section, Utility(rawValue: utility)) }

    var body: some View {
        NavigationSplitView {
            Sidebar(place: place).navigationSplitViewColumnWidth(190)
        } detail: {
            Group {
                switch section {
                case .home: OverviewView(section: $section)
                case .clean: CleanSection()
                case .organize: OrganizeView()
                case .apps: AppsSection()
                case .tools: if let one = place.utility { UtilityView(utility: one).id(one) } else { UtilitiesView() }
                case .settings: SettingsView()
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(place.utility?.name ?? section.title)
            // Cada pantalla ya lleva su propio titular.
            .toolbar(removing: .title)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        }
        .containerBackground(for: .window) { Backdrop(theme: theme) }
        .frame(minWidth: 860, minHeight: 600)
        .task { if !model.hasScanned { await model.scan() } }
        .onChange(of: section) { AppDelegate.updateMonitor() }
        .onChange(of: isDeveloper) { Task { await model.scan() } }
        .sheet(isPresented: Binding { !welcomed } set: { welcomed = !$0 }) { WelcomeView().themed() }
    }
}

/// Filas propias y no `List`: macOS pinta la selección de una lista con su color y no deja cambiarla.
private struct Sidebar: View {
    @Environment(\.theme) private var theme
    let place: Place
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 4) {
            ForEach(AppSection.main) { row(Place($0)) }
            VStack(spacing: 2) { ForEach(Utility.allCases) { row(Place(.tools, $0)) } }
            Spacer(minLength: 8)
            row(Place(.settings))
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusable().focusEffectDisabled().focused($isFocused)
        .onMoveCommand { direction in
            let all = Place.all, step = direction == .down ? 1 : direction == .up ? -1 : 0
            if let index = all.firstIndex(of: place), all.indices.contains(index + step) { all[index + step].save() }
        }
        // El mismo degradado que la ventana y a su misma altura: tapa el material de la barra y no se nota el corte.
        .background { Backdrop(theme: theme) }
        .accessibilityElement(children: .contain).accessibilityLabel("Secciones")
    }

    private func row(_ item: Place) -> some View {
        let isActive = item == place, utility = item.utility, isOn = utility?.isOn ?? false
        return HStack(spacing: 8) {
            IconView(icon: utility?.icon ?? item.section.icon, size: utility == nil ? 18 : 16).foregroundStyle(isActive ? theme.accent : Palette.ink)
            Text(utility?.shortName ?? item.section.title).fontWeight(isActive ? .semibold : .regular)
            Spacer(minLength: 0)
            // Se ve cuáles están encendidas sin entrar en ellas.
            if isOn { Circle().fill(theme.accent).frame(width: 6, height: 6).padding(.trailing, 2) }
        }
        .padding(.leading, utility == nil ? 8 : 20).padding(.trailing, 8).frame(maxWidth: .infinity, minHeight: utility == nil ? 32 : 28, alignment: .leading)
        .background(isActive ? theme.card : .clear, in: .rect(cornerRadius: 10, style: .continuous))
        .overlay { if isActive { KeyboardRing(isFocused: isFocused, radius: 10) } }
        .contentShape(.rect)
        .onTapGesture { item.save() }
        .accessibilityElement(children: .ignore).accessibilityLabel(utility?.name ?? item.section.title)
        .accessibilityValue(utility == nil ? "" : isOn ? String(localized: "Encendido") : String(localized: "Apagado"))
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { item.save() }
    }
}
