import AppKit

/// La barra de progreso de YouTube en Safari. Tras una pausa, Safari puede rechazar los saltos aunque el vídeo siga: pasa a mandar otro sonido
/// de la página, que no los admite. La barra sigue atendiendo a Accesibilidad, sin traer la ventana delante: cada toque son 5 segundos.
/// Solo la pestaña que se ve en cada ventana. Se usa siempre desde la misma cola.
final class VideoBar: @unchecked Sendable {
    static let step = 5.0
    private static let safari = "com.apple.Safari"
    private let app: String
    /// La última que valió, para no recorrer la página en cada paso del dedo.
    private var last: Found?
    /// Sin vídeo a la vista no se vuelve a buscar en cada paso.
    private var restsUntil = Date.distantPast

    private struct Found { let bar, player: AXUIElement }

    init(app: String = VideoBar.safari) { self.app = app }

    static func presses(for seconds: Double) -> Int { max(1, Int((abs(seconds) / step).rounded())) }

    /// `false` si no hay ningún vídeo en marcha que mover.
    func move(by seconds: Double) -> Bool {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: app).first?.processIdentifier else { return false }
        return move(by: seconds, in: pid)
    }

    func move(by seconds: Double, in pid: pid_t) -> Bool {
        if last.map({ Self.isPlaying($0.player) }) != true {
            guard Date.now >= restsUntil else { return false }
            last = find(in: pid)
            if last == nil { restsUntil = .now.addingTimeInterval(2) }
        }
        guard let last else { return false }
        let action = (seconds > 0 ? kAXIncrementAction : kAXDecrementAction) as CFString
        for _ in 0..<Self.presses(for: seconds) where AXUIElementPerformAction(last.bar, action) != .success { return false }
        return true
    }

    private func find(in pid: pid_t) -> Found? {
        // Safari prepara el contenido de la página la primera vez que se le pregunta, y tarda más si está cargando.
        for attempt in 0..<10 {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.2) }
            var isLoading = false
            for window in WindowServer.elements(of: pid) { if let found = Self.search(window, isLoading: &isLoading) { return found } }
            if !isLoading { break }
        }
        var isLoading = false
        for window in WindowServer.elementsElsewhere(of: pid) { if let found = Self.search(window, isLoading: &isLoading) { return found } }
        return nil
    }

    /// `isLoading`: la ventana todavía no enseña su página, o es de YouTube y aún no tiene reproductor.
    private static func search(_ window: AXUIElement, isLoading: inout Bool) -> Found? {
        let limit = Date.now.addingTimeInterval(0.5)
        var isReady = false
        defer { if !isReady { isLoading = true } }
        var pending: [(element: AXUIElement, player: AXUIElement?)] = [(window, nil)]
        while let (element, outer) = pending.popLast(), Date.now < limit {
            var player = outer
            switch value(element, kAXRoleAttribute) as? String {
            case "AXWebArea":
                guard let host = (value(element, kAXURLAttribute) as? URL)?.host(), host == "youtube.com" || host.hasSuffix(".youtube.com") else {
                    isReady = true
                    continue
                }
            case kAXSliderRole:
                if let player, classes(element).contains("ytp-progress-bar") { return Found(bar: element, player: player) }
            case kAXGroupRole where player == nil:
                let names = classes(element)
                if names.contains("html5-video-player") {
                    isReady = true
                    guard names.contains("playing-mode") else { continue }
                    player = element
                }
            default: break
            }
            pending += (value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).reversed().map { ($0, player) }
        }
        return nil
    }

    private static func isPlaying(_ player: AXUIElement) -> Bool { classes(player).contains("playing-mode") }

    private static func classes(_ element: AXUIElement) -> [String] { value(element, "AXDOMClassList") as? [String] ?? [] }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.3)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
