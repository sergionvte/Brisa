import AppKit

/// Cuántos escritorios hay. Apple no lo ofrece, así que se pregunta al servidor de ventanas, solo al empezar un gesto.
enum Spaces {
    /// Lo que macOS cuenta como avanzar un escritorio entero: con dos es 2; con tres, 1,5; con muchos se acerca a 1.
    static func span(count: Int) -> Double { count > 1 ? Double(count) / Double(count - 1) : 1 }

    /// En la pantalla donde está el puntero, que es la que se mueve.
    static func span() -> Double { span(count: count()) }

    /// Incluye las apps a pantalla completa, que también ocupan un sitio en la fila.
    static func count() -> Int {
        let displays = displays()
        let here = displays.count > 1 ? displayUnderPointer() : nil
        let display = displays.first { $0["Display Identifier"] as? String == here } ?? displays.first
        return (display?["Spaces"] as? [Any])?.count ?? 0
    }

    /// Cada pantalla con sus escritorios, tal como los da el servidor de ventanas.
    static func displays() -> [[String: Any]] {
        guard let copySpaces, let connection else { return [] }
        return copySpaces(connection())?.takeRetainedValue() as? [[String: Any]] ?? []
    }

    /// Si en la pantalla principal se ve una app a pantalla completa. Cada una tiene su propio escritorio, de tipo 4.
    static func isFullScreen() -> Bool {
        let id = CGDisplayCreateUUIDFromDisplayID(CGMainDisplayID())?.takeRetainedValue()
        return isFullScreen(displays(), main: id.flatMap { CFUUIDCreateString(nil, $0) as String? })
    }

    /// Con los mismos escritorios en todas las pantallas solo hay una entrada, y no lleva el identificador de ninguna.
    static func isFullScreen(_ displays: [[String: Any]], main: String?) -> Bool {
        let display = displays.first { $0["Display Identifier"] as? String == main } ?? displays.first
        return (display?["Current Space"] as? [String: Any])?["type"] as? Int == 4
    }

    private static func displayUnderPointer() -> String? {
        var display = CGDirectDisplayID(), found: UInt32 = 0
        guard let position = CGEvent(source: nil)?.location, CGGetDisplaysWithPoint(position, 1, &display, &found) == .success, found > 0,
              let id = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, id) as String?
    }

    typealias Connection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    static let connection: Connection? = symbol("SLSMainConnectionID")
    private static let copySpaces: CopySpaces? = symbol("SLSCopyManagedDisplaySpaces")

    /// Función del servidor de ventanas, o nulo si esta versión de macOS ya no la tiene.
    static func symbol<T>(_ name: String, in library: String = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight") -> T? {
        guard let handle = dlopen(library, RTLD_LAZY), let address = dlsym(handle, name) else { return nil }
        return unsafeBitCast(address, to: T.self)
    }
}
