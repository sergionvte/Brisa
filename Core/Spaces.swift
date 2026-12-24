import AppKit

/// Cuántos escritorios hay. Apple no lo ofrece, así que se pregunta al servidor de ventanas, solo al empezar un gesto.
enum Spaces {
    /// Lo que macOS cuenta como avanzar un escritorio entero: con dos es 2; con tres, 1,5; con muchos se acerca a 1.
    static func span(count: Int) -> Double { count > 1 ? Double(count) / Double(count - 1) : 1 }

    /// En la pantalla donde está el puntero, que es la que se mueve.
    static func span() -> Double { span(count: count()) }

    /// Incluye las apps a pantalla completa, que también ocupan un sitio en la fila.
    static func count() -> Int {
        guard let copySpaces, let connection, let displays = copySpaces(connection())?.takeRetainedValue() as? [[String: Any]] else { return 0 }
        let here = displays.count > 1 ? displayUnderPointer() : nil
        let display = displays.first { $0["Display Identifier"] as? String == here } ?? displays.first
        return (display?["Spaces"] as? [Any])?.count ?? 0
    }

    private static func displayUnderPointer() -> String? {
        var display = CGDirectDisplayID(), found: UInt32 = 0
        guard let position = CGEvent(source: nil)?.location, CGGetDisplaysWithPoint(position, 1, &display, &found) == .success, found > 0,
              let id = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, id) as String?
    }

    private typealias Connection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private static let connection: Connection? = symbol("SLSMainConnectionID")
    private static let copySpaces: CopySpaces? = symbol("SLSCopyManagedDisplaySpaces")

    private static func symbol<T>(_ name: String) -> T? {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY), let address = dlsym(library, name) else { return nil }
        return unsafeBitCast(address, to: T.self)
    }
}
