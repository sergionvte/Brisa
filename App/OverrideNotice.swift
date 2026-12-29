import AppKit
import ApplicationServices

/// El aviso de macOS 27.3 de que una app puede controlar a otras: las capas con un puntero.
/// macOS no hace caso al interruptor cuando el icono aparece, solo a un cambio posterior, y lo vuelve a poner
/// al desbloquear la pantalla o al reiniciarse la barra. Por eso hay que mirar de vez en cuando.
@MainActor
final class OverrideNotice {
    nonisolated static let id = "com.apple.accessibility.AXVisualSupportAgent"

    private var watch: Task<Void, Never>?
    private var tokens: [(NotificationCenter, any NSObjectProtocol)] = []

    /// Avisa cuando el icono se ve; la respuesta es si se ha intentado quitar. Sin permiso de Accesibilidad no se puede saber: avisa solo tras cada suceso.
    func start(_ isShown: @escaping @MainActor () -> Bool) {
        guard watch == nil else { return }
        look(isShown)
        let workspace = NSWorkspace.shared.notificationCenter, system = DistributedNotificationCenter.default()
        observe(workspace, NSWorkspace.didWakeNotification, isShown)
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification, isShown)
        observe(system, Notification.Name("com.apple.screenIsUnlocked"), isShown)
        observe(workspace, NSWorkspace.didLaunchApplicationNotification, isShown) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            return [Self.id, "com.apple.MenuBarAgent"].contains(app?.bundleIdentifier ?? "")
        }
    }

    func stop() {
        watch?.cancel()
        watch = nil
        tokens.forEach { $0.0.removeObserver($0.1) }
        tokens = []
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ isShown: @escaping @MainActor () -> Bool,
                         when matches: @escaping @Sendable (Notification) -> Bool = { _ in true }) {
        tokens.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
            guard matches(note) else { return }
            MainActor.assumeIsolated { self?.look(isShown) }
        }))
    }

    private func look(_ isShown: @escaping @MainActor () -> Bool) {
        watch?.cancel()
        watch = Task {
            // Tras un suceso, macOS tarda un poco en ponerlo.
            try? await Task.sleep(for: .seconds(3), tolerance: .seconds(1))
            if !Task.isCancelled, !AXIsProcessTrusted() {
                _ = isShown()
                return
            }
            // Si no hay manera de quitarlo, deja de insistir hasta el siguiente suceso.
            var tries = 0
            while !Task.isCancelled, tries < 3 {
                if await Self.isVisible() {
                    guard !Task.isCancelled else { return }
                    if isShown() { tries += 1 }
                } else { tries = 0 }
                try? await Task.sleep(for: .seconds(30), tolerance: .seconds(10))
            }
        }
    }

    /// Escondido sigue teniendo sitio: lo que cuenta es si en ese punto de la pantalla está él.
    @concurrent private nonisolated static func isVisible() async -> Bool {
        guard let agent = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { return false }
        let app = AXUIElementCreateApplication(agent.processIdentifier), screen = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(app, 0.3)
        AXUIElementSetMessagingTimeout(screen, 0.3)
        func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }
        guard let bar = value(app, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return false }
        for icon in value(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            var origin = CGPoint.zero, size = CGSize.zero, hit: AXUIElement?, owner: pid_t = 0
            guard let position = value(icon, kAXPositionAttribute), let extent = value(icon, kAXSizeAttribute),
                  CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID(),
                  AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(extent as! AXValue, .cgSize, &size), size.width > 4,
                  AXUIElementCopyElementAtPosition(screen, Float(origin.x + size.width / 2), Float(origin.y + size.height / 2), &hit) == .success,
                  let hit, AXUIElementGetPid(hit, &owner) == .success else { continue }
            if owner == agent.processIdentifier { return true }
        }
        return false
    }
}
