import AppKit
import ServiceManagement
import SwiftUI

/// Brisa está en el Dock solo mientras tiene una ventana abierta; el icono de la barra de menús se queda siempre.
/// Al iniciar sesión arranca directamente en la barra, sin ventana.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Nulo hasta que macOS termina de arrancar la app y se sabe quién la abrió.
    private static var isSilentLaunch: Bool?
    private var signals: [DispatchSourceSignal] = []
    /// La pone `MenuBarIcon`, que es quien puede abrir ventanas de SwiftUI.
    static var openMainWindow: (() -> Void)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Appearance.current.apply()
        // Que cerrarla desde fuera también pase por `applicationWillTerminate`, que devuelve a macOS su ⌘ Tab.
        signals = [SIGTERM, SIGINT].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
            source.resume()
            return source
        }
        DeveloperTools.registerDefault()
        // Cuanto antes, para no asomar en el Dock. La marca de Apple todavía no ha llegado.
        if Self.startsWithSession(isMarked: false) { NSApp.setActivationPolicy(.accessory) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let isMarked = event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        let isSilent = Self.startsWithSession(isMarked: isMarked)
        if isSilent { NSApp.setActivationPolicy(.accessory) }
        Self.isSilentLaunch = isSilent
        Self.openAtLaunch()
        SpareMemory.giveBack(after: 15)

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowBecameKey), name: NSWindow.didBecomeKeyNotification, object: nil)
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
        center.addObserver(self, selector: #selector(windowVisibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    }

    private static func startsWithSession(isMarked: Bool) -> Bool {
        LoginLaunch.isSilent(isMarked: isMarked, isLoginItem: SMAppService.mainApp.status == .enabled, sessionStart: LoginLaunch.sessionStart())
    }

    /// Se llama al terminar de arrancar y al aparecer el icono, que no siempre van en ese orden; abre la ventana con las dos cosas listas.
    static func openAtLaunch() {
        guard let isSilent = isSilentLaunch, let openMainWindow else { return }
        isSilentLaunch = nil
        if !isSilent { openMainWindow() }
    }

    /// Lleva la ventana a una sección, o a la última que se vio.
    static func open(_ section: AppSection?) {
        if let section { UserDefaults.standard.set(section.rawValue, forKey: "section") }
        openMainWindow?()
        NSApp.activate()
    }

    /// Abrirla otra vez desde Spotlight o Finder cuando solo vive en la barra.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard Self.regularWindows.isEmpty else { return true }
        Self.openMainWindow?()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { Utilities.shared.stopAll() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    static func showInDock() {
        WindowState.shared.opened()
        guard NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    /// Ventanas de verdad, minimizadas incluidas; el panel de la barra de menús no cuenta.
    private static var regularWindows: [NSWindow] {
        NSApp.windows.filter { $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }
    }

    /// La ventana del panel de la barra; la apunta `PanelProbe`.
    static weak var panelWindow: NSWindow?

    @objc private func windowVisibilityChanged(_ notification: Notification) { Self.updateMonitor() }

    /// Solo Inicio y Apps → Abiertas enseñan datos en vivo; en las demás secciones no se mide nada.
    private static var liveContent: (meters: Bool, apps: Bool) {
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "section").flatMap(AppSection.init) ?? .home {
        case .home: return (true, false)
        case .apps:
            let isOpenTab = defaults.string(forKey: "appsTab").flatMap(AppsTab.init) ?? .open == .open
            return (isOpenTab, isOpenTab)
        default: return (false, false)
        }
    }

    /// Los medidores siguen a lo que se ve: tapada del todo, minimizada o cerrada cuenta como no visible.
    static func updateMonitor() {
        func isSeen(_ window: NSWindow) -> Bool { window.isVisible && window.occlusionState.contains(.visible) }
        let live = liveContent, isWindowSeen = NSApp.windows.contains { $0.canBecomeMain && $0 !== panelWindow && isSeen($0) }
        let isPanelSeen = panelWindow.map(isSeen) ?? false
        MenuPanel.shared.visibilityChanged(isPanelSeen)
        Monitor.shared.watch(window: live.meters && isWindowSeen, panel: isPanelSeen, apps: live.apps && isWindowSeen || MenuPanel.shared.showsApps && isPanelSeen)
    }

    @objc private func windowBecameKey(_ notification: Notification) {
        if (notification.object as? NSWindow)?.canBecomeMain == true { Self.showInDock() }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing.canBecomeMain else { return }
        if closing.identifier?.rawValue.hasPrefix("main") == true { WindowState.shared.closed() }
        if Self.regularWindows.allSatisfy({ $0 === closing }) { NSApp.setActivationPolicy(.accessory) }
    }
}

@MainActor @Observable final class WindowState {
    static let shared = WindowState()
    /// Falso hasta que se abre: al arrancar con la sesión no se prepara.
    private(set) var isInUse = false
    @ObservationIgnored private var release: Task<Void, Never>?

    func opened() {
        release?.cancel()
        release = nil
        if !isInUse { isInUse = true }
    }

    /// Espera un poco, por si se cerró sin querer, y no interrumpe una limpieza.
    func closed() {
        release?.cancel()
        release = Task {
            repeat { try? await Task.sleep(for: .seconds(10), tolerance: .seconds(2)) } while !Task.isCancelled && AppModel.shared.isWorking
            guard !Task.isCancelled else { return }
            isInUse = false
            SpareMemory.giveBack()
        }
    }
}

/// Lo que se abre y se cierra deja memoria libre que la app se guarda por si acaso; esto se la devuelve a macOS.
@MainActor enum SpareMemory {
    private static var waiting: Task<Void, Never>?
    /// Varias seguidas cuentan como una.
    static func giveBack(after seconds: Double = 3) {
        waiting?.cancel()
        waiting = Task {
            guard (try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(1))) != nil else { return }
            await inBackground(.utility) { _ = malloc_zone_pressure_relief(nil, 0) }
        }
    }
}

/// En qué página está el panel de la barra. Ordenar no figura aquí: manda `OrganizerStore`, que sigue aunque se cierre.
@MainActor @Observable final class MenuPanel {
    static let shared = MenuPanel()
    /// La página Memoria: solo entonces se lee la lista de apps.
    var showsApps = false { didSet { if showsApps != oldValue { AppDelegate.updateMonitor() } } }
    @ObservationIgnored private var isSeen = false

    /// Al cerrarse vuelve a la principal: abrirlo siempre empieza por lo que hay ahora.
    func visibilityChanged(_ new: Bool) {
        guard new != isSeen else { return }
        isSeen = new
        guard !new else { return }
        showsApps = false
        OrganizerStore.shared.panelClosed()
        SpareMemory.giveBack()
    }
}

/// Va dentro del panel de la barra para saber en qué ventana lo muestra macOS.
struct PanelProbe: NSViewRepresentable {
    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            AppDelegate.panelWindow = window
            // La ventana todavía se está mostrando.
            DispatchQueue.main.async { AppDelegate.updateMonitor() }
        }
    }
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}
