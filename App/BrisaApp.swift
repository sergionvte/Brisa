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
            CommandMenu("Ir") {
                ForEach(Array(AppSection.main.enumerated()), id: \.element) { index, section in
                    Button(section.title) { UserDefaults.standard.set(section.rawValue, forKey: "section") }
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
        case .home: "Inicio"
        case .clean: "Limpiar"
        case .organize: "Organizar"
        case .apps: "Apps"
        case .tools: "Utilidades"
        case .settings: "Ajustes"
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
                            Text("General").tag(CleanTab.system)
                            Text("Desarrollo").tag(CleanTab.development)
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
    @AppStorage("welcomed") private var welcomed = false
    @AppStorage(DeveloperTools.key) private var isDeveloper = false

    var body: some View {
        NavigationSplitView {
            List(AppSection.main, selection: Binding { section } set: { section = $0 ?? section }) {
                item in
                Label { Text(item.title) } icon: { IconView(icon: item.icon, size: 19).foregroundStyle(Palette.ink) }
                    .font(.body.weight(item == section ? .semibold : .regular)).foregroundStyle(Palette.ink).padding(.vertical, 5)
            }
            .navigationSplitViewColumnWidth(210)
            .safeAreaInset(edge: .bottom) { SidebarFooter(section: $section) }
        } detail: {
            Group {
                switch section {
                case .home: OverviewView(section: $section)
                case .clean: CleanSection()
                case .organize: OrganizeView()
                case .apps: AppsSection()
                case .tools: UtilitiesView()
                case .settings: SettingsView()
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(section.title)
            // Cada pantalla ya lleva su propio titular.
            .toolbar(removing: .title)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        }
        .containerBackground(for: .window) { Backdrop(theme: theme) }
        .frame(minWidth: 860, minHeight: 600)
        .task { if !model.hasScanned { await model.scan() } }
        .onChange(of: section) { AppDelegate.updateMonitor() }
        .onChange(of: isDeveloper) { Task { await model.scan() } }
        .sheet(isPresented: Binding { !welcomed } set: { welcomed = !$0 }) { WelcomeView() }
    }
}
