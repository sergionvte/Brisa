import AppKit

/// En Safari, un vídeo en pausa a pantalla completa queda bajo la capa de Texto en vivo, que se guarda los clics para sí.
/// Si el ratón se mueve un poco entre pulsar y soltar, la capa lo deja pasar y la página recibe un clic normal.
enum PausedVideo {
    /// Puntos que hay que separarse; con 4 la capa todavía se queda el clic.
    static let nudge = 8.0

    /// Dónde soltar para que el clic pase, sin salirse de la pantalla.
    static func release(pressed: CGPoint, released: CGPoint, screen: CGRect) -> CGPoint {
        guard hypot(released.x - pressed.x, released.y - pressed.y) < nudge else { return released }
        return CGPoint(x: pressed.x + (pressed.x + nudge < screen.maxX ? nudge : -nudge), y: pressed.y)
    }

    /// La capa cuelga directamente de la ventana; todo lo demás, incluido el vídeo en marcha, está dentro de una página.
    static func isCovered(at point: CGPoint, app prefix: String = "com.apple.Safari") -> Bool {
        guard let pid = fullScreenApp(at: point), NSRunningApplication(processIdentifier: pid)?.bundleIdentifier?.hasPrefix(prefix) == true else { return false }
        let safari = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(safari, 0.2)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(safari, Float(point.x), Float(point.y), &hit) == .success, let hit,
              attribute("AXRole", of: hit) as? String == "AXGroup",
              let parent = attribute("AXParent", of: hit), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
        let window = parent as! AXUIElement
        return attribute("AXRole", of: window) as? String == "AXWindow" && attribute("AXFullScreen", of: window) as? Bool == true
    }

    /// Dueño de la ventana que llena la pantalla bajo el puntero. Lo sabe macOS, sin molestar a la app, y vale desde que se
    /// ve el escritorio: la app no pasa a estar activa hasta que termina la animación.
    private static func fullScreenApp(at point: CGPoint) -> pid_t? {
        let screen = screen(at: point)
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] else { return nil }
        for window in windows where window[kCGWindowLayer] as? Int == 0 {
            guard let bounds = (window[kCGWindowBounds] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), bounds.contains(point) else { continue }
            return bounds.width >= screen.width && bounds.height >= screen.height * 0.9 ? window[kCGWindowOwnerPID] as? pid_t : nil
        }
        return nil
    }

    static func screen(at point: CGPoint) -> CGRect {
        var display = CGDirectDisplayID(), found: UInt32 = 0
        return CGGetDisplaysWithPoint(point, 1, &display, &found) == .success && found > 0 ? CGDisplayBounds(display) : .infinite
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.2)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    /// Pregunta mientras el botón sigue pulsado, para no retrasar el clic; la respuesta solo hace falta al soltarlo.
    final class Question: @unchecked Sendable {
        let point: CGPoint
        private var answer = false
        private let answered = DispatchSemaphore(value: 0)
        private static let queue = DispatchQueue(label: "Brisa: vídeo en pausa", qos: .userInteractive)

        init(_ point: CGPoint, covers: @escaping @Sendable (CGPoint) -> Bool) {
            self.point = point
            Self.queue.async { [self] in
                answer = covers(point)
                answered.signal()
            }
        }

        /// Si Safari no contesta a tiempo, el clic sigue su curso.
        func isCovered() -> Bool { answered.wait(timeout: .now() + 0.2) == .success && answer }
    }
}
