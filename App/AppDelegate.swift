import AppKit

/// Brisa está en el Dock solo mientras tiene una ventana abierta; el icono de la barra de menús se queda siempre.
/// Al iniciar sesión arranca directamente en la barra, sin ventana.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static var launchedAtLogin = false
    /// La pone `MenuBarIcon`, que es quien puede abrir ventanas de SwiftUI.
    static var openMainWindow: (() -> Void)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Appearance.current.apply()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        Self.launchedAtLogin = event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if Self.launchedAtLogin { NSApp.setActivationPolicy(.accessory) }

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowBecameKey), name: NSWindow.didBecomeKeyNotification, object: nil)
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
    }

    /// Abrirla otra vez desde Spotlight o Finder cuando solo vive en la barra.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard Self.regularWindows.isEmpty else { return true }
        Self.openMainWindow?()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    static func showInDock() {
        guard NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    /// Ventanas de verdad, minimizadas incluidas; el panel de la barra de menús no cuenta.
    private static var regularWindows: [NSWindow] {
        NSApp.windows.filter { $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }
    }

    @objc private func windowBecameKey(_ notification: Notification) {
        if (notification.object as? NSWindow)?.canBecomeMain == true { Self.showInDock() }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing.canBecomeMain else { return }
        if Self.regularWindows.allSatisfy({ $0 === closing }) { NSApp.setActivationPolicy(.accessory) }
    }
}
