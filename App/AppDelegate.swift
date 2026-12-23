import AppKit
import SwiftUI

/// Brisa está en el Dock solo mientras tiene una ventana abierta; el icono de la barra de menús se queda siempre.
/// Al iniciar sesión arranca directamente en la barra, sin ventana.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static var launchedAtLogin = false
    /// La pone `MenuBarIcon`, que es quien puede abrir ventanas de SwiftUI.
    static var openMainWindow: (() -> Void)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Appearance.current.apply()
        DeveloperTools.registerDefault()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        Self.launchedAtLogin = event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if Self.launchedAtLogin { NSApp.setActivationPolicy(.accessory) }

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowBecameKey), name: NSWindow.didBecomeKeyNotification, object: nil)
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
        center.addObserver(self, selector: #selector(windowVisibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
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

    /// Los medidores siguen a lo que se ve: tapada del todo, minimizada o cerrada cuenta como no visible.
    static func updateMonitor() {
        func isSeen(_ window: NSWindow) -> Bool { window.isVisible && window.occlusionState.contains(.visible) }
        Monitor.shared.watch(window: NSApp.windows.contains { $0.canBecomeMain && $0 !== panelWindow && isSeen($0) },
                             panel: panelWindow.map(isSeen) ?? false)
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
    private(set) var isInUse = true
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
            // Tras soltar las vistas, la memoria libre se devuelve a macOS.
            try? await Task.sleep(for: .seconds(1))
            malloc_zone_pressure_relief(nil, 0)
        }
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
