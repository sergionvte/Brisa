import SwiftUI

@main
struct BrisaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    private let model = AppModel.shared

    var body: some Scene {
        Window("Brisa", id: "main") {
            RootView().environment(model).themed()
        }
        .defaultSize(width: 940, height: 680)
        .commands {
            CommandMenu("Ir") {
                ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title) { UserDefaults.standard.set(section.rawValue, forKey: "section") }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
        }
        // La abre MenuBarIcon, que sabe si la app arrancó con la sesión.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        MenuBarExtra {
            MenuBarView().environment(model).themed()
        } label: {
            MenuBarIcon().environment(model)
        }
        .menuBarExtraStyle(.window)

        Settings { SettingsView().themed() }
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case home, clean, organize, apps
    var id: Self { self }
    var title: String {
        switch self {
        case .home: "Inicio"
        case .clean: "Limpiar"
        case .organize: "Organizar"
        case .apps: "Apps"
        }
    }
    var symbol: String {
        switch self {
        case .home: "house"
        case .clean: "sparkles"
        case .organize: "folder"
        case .apps: "square.grid.2x2"
        }
    }
}

enum CleanTab: String { case system, development }
enum AppsTab: String { case open, installed }

/// Las pestañas viven en la barra de herramientas para no sumar secciones.
struct CleanSection: View {
    @AppStorage("cleanTab") private var tab = CleanTab.system
    var body: some View {
        Group { if tab == .system { CleanupView() } else { DevelopView() } }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Qué limpiar", selection: $tab) {
                        Text("Sistema").tag(CleanTab.system)
                        Text("Desarrollo").tag(CleanTab.development)
                    }.pickerStyle(.segmented)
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
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @AppStorage("section") private var section = AppSection.home

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: Binding { section } set: { section = $0 ?? section }) {
                Label($0.title, systemImage: $0.symbol).listItemTint(theme.accent)
            }
            .navigationSplitViewColumnWidth(210)
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
        } detail: {
            Group {
                switch section {
                case .home: OverviewView(section: $section)
                case .clean: CleanSection()
                case .organize: OrganizeView()
                case .apps: AppsSection()
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.wash)
            .navigationTitle(section.title)
        }
        .frame(minWidth: 820, minHeight: 560)
        .task { if !model.hasScanned { await model.scan() } }
    }
}
