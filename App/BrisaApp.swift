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
        .windowStyle(.hiddenTitleBar)
        .commands {
            // Esconder el menú lateral, en Visualización.
            SidebarCommands()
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
                Button("Escribir a soporte") { Support.write() }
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

    func save() {
        UserDefaults.standard.set(utility?.rawValue ?? "", forKey: Self.utilityKey)
        UserDefaults.standard.set(section.rawValue, forKey: "section")
    }
}

enum CleanTab: String { case system, development }
enum AppsTab: String { case open, installed }

struct CleanSection: View {
    @AppStorage("cleanTab") private var tab = CleanTab.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    var body: some View { if tab == .system || !isDeveloper { CleanupView() } else { DevelopView() } }
}
/// Las pestañas van junto al titular de su pantalla: no suman secciones.
struct CleanTabs: View {
    @AppStorage("cleanTab") private var tab = CleanTab.system
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    var body: some View {
        if isDeveloper {
            Segments(title: String(localized: "Qué limpiar"), options: [CleanTab.system, .development], selection: $tab) { $0 == .system ? "Mac" : String(localized: "Proyectos") }
        }
    }
}

struct AppsSection: View {
    @AppStorage("appsTab") private var tab = AppsTab.open
    var body: some View {
        Group { if tab == .open { MemoryView() } else { AppsView() } }
            .onChange(of: tab) { AppDelegate.updateMonitor() }
    }
}
struct AppsTabs: View {
    @AppStorage("appsTab") private var tab = AppsTab.open
    var body: some View {
        Segments(title: String(localized: "Qué apps ver"), options: [AppsTab.open, .installed], selection: $tab) { $0 == .open ? String(localized: "Abiertas") : String(localized: "Instaladas") }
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
            Sidebar(section: section).toolbar(removing: .sidebarToggle).navigationSplitViewColumnWidth(172)
        } detail: {
            Group {
                switch section {
                case .home: OverviewView(section: $section)
                case .clean: CleanSection()
                case .organize: OrganizeView()
                case .apps: AppsSection()
                case .tools: if let one = place.utility, one.isWide { UtilityView(utility: one).id(one) } else { UtilitiesView(chosen: place.utility ?? .awake) }
                case .settings: SettingsView()
                }
            }
            .scrollContentBackground(.hidden)
            .padding([.trailing, .bottom], 10)
            .navigationTitle(place.utility.flatMap { $0.isWide ? $0.name : nil } ?? section.title)
            // Cada pantalla ya lleva su propio titular y sus controles: sin barra de herramientas, nada les quita los clics.
            .toolbar(removing: .title)
        }
        .containerBackground(for: .window) { Backdrop(theme: theme) }
        .frame(minWidth: 860, minHeight: 600)
        .task { if !model.hasScanned { await model.scan() } }
        .onChange(of: section) { AppDelegate.updateMonitor() }
        .onChange(of: isDeveloper) { Task { await model.scan() } }
        .sheet(isPresented: Binding { !welcomed } set: { welcomed = !$0 }) { WelcomeView().themed() }
    }
}

/// Quita la línea que macOS dibuja entre el menú lateral y el panel, que ya tiene su propia forma.
/// `setDividerColor:` no está documentado: si un día falta, vuelve la línea y nada más.
private struct DividerEraser: NSViewRepresentable {
    final class Eraser: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, let split = sequence(first: self as NSView, next: \.superview).lazy.compactMap({ $0 as? NSSplitView }).first,
                  split.responds(to: NSSelectorFromString("setDividerColor:")) else { return }
            split.setValue(NSColor.clear, forKey: "dividerColor")
        }
    }
    func makeNSView(context: Context) -> Eraser { Eraser() }
    func updateNSView(_ view: Eraser, context: Context) {}
}

/// Filas propias y no `List`: macOS pinta la selección de una lista con su color y no deja cambiarla.
private struct Sidebar: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let section: AppSection
    @FocusState private var isFocused: Bool
    @Namespace private var places

    var body: some View {
        VStack(spacing: 4) {
            ForEach(AppSection.main) { row($0) }
            Spacer(minLength: 8)
            row(.settings)
        }
        // Un solo fondo que se desliza hasta la sección elegida.
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(scheme == .dark ? theme.chip : theme.card)
                .matchedGeometryEffect(id: section, in: places, isSource: false).animation(reduceMotion ? nil : .snappy(duration: 0.28), value: section)
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusable().focusEffectDisabled().focused($isFocused)
        .onMoveCommand { direction in
            let all = AppSection.allCases, step = direction == .down ? 1 : direction == .up ? -1 : 0
            if let index = all.firstIndex(of: section), all.indices.contains(index + step) { Place(all[index + step]).save() }
        }
        // El mismo fondo que la ventana: tapa el material de la barra y no se nota el corte.
        .background { Backdrop(theme: theme) }
        .background { DividerEraser() }
        .accessibilityElement(children: .contain).accessibilityLabel("Secciones")
    }

    private func row(_ item: AppSection) -> some View {
        let isActive = item == section
        return HStack(spacing: 10) {
            IconView(icon: item.icon, size: 18).sways(isActive)
            Text(item.title).fontWeight(isActive ? .semibold : .regular).lineLimit(1)
            Spacer(minLength: 0)
        }
        .foregroundStyle(isActive ? Palette.ink : Palette.soft)
        .padding(.horizontal, 11).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .matchedGeometryEffect(id: item, in: places)
        .overlay { if isActive { KeyboardRing(isFocused: isFocused, radius: 11) } }
        .contentShape(.rect)
        // Pulsar Utilidades desde la pantalla de una de ellas vuelve a la lista.
        .onClick { Place(item).save() }
        .accessibilityElement(children: .ignore).accessibilityLabel(item.title)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { Place(item).save() }
    }
}
