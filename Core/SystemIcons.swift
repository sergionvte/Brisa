import Foundation

/// Los iconos de Apple que se pueden quitar de la barra de menús. El nombre es el del ajuste de macOS.
enum SystemIcon: String, CaseIterable {
    case wifi = "WiFi", battery = "Battery", sound = "Sound", bluetooth = "Bluetooth", airDrop = "AirDrop"
    case focus = "FocusModes", mirroring = "ScreenMirroring", display = "Display", nowPlaying = "NowPlaying"
}

/// Dónde guarda macOS si salen: un número por icono, o nada si nunca se ha cambiado. La barra se entera al momento y no hace falta permiso.
struct SystemIconStore: Sendable {
    var read: @Sendable (SystemIcon) throws -> Int?
    var write: @Sendable (SystemIcon, Int?) throws -> Void

    static let system = SystemIconStore { icon in
        guard sync() else { throw MenuBarSwitches.Failure.unreadable }
        guard let value = CFPreferencesCopyValue(icon.rawValue as CFString, app, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) else { return nil }
        guard let number = value as? Int else { throw MenuBarSwitches.Failure.unreadable }
        return number
    } write: { icon, value in
        CFPreferencesSetValue(icon.rawValue as CFString, value.map { $0 as CFNumber }, app, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        guard sync() else { throw MenuBarSwitches.Failure.notSaved }
    }

    private static var app: CFString { "com.apple.controlcenter" as CFString }
    private static func sync() -> Bool { CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) }
}

/// Esconde los iconos de Apple elegidos, los saca con la flecha y al final los deja como estaban.
/// Lo que había se apunta en disco antes de cambiarlo, para poder devolverlo aunque Brisa se cierre de golpe.
struct SystemIconHider {
    static let key = "menuBarSystem"
    var store: SystemIconStore
    let defaults: UserDefaults

    /// Lo que tenía cada uno antes de tocarlo; -1 si no tenía nada.
    private var originals: [String: Int] { defaults.dictionary(forKey: Self.key) as? [String: Int] ?? [:] }
    /// Los que ha cambiado Brisa y siguen pendientes de volver a como estaban.
    var owned: Set<SystemIcon> { Set(originals.keys.compactMap(SystemIcon.init)) }

    // Los números son marcas sumadas: 2, sale en la barra; 8, no sale; 16, elegido a mano.
    private static func hidden(_ original: Int) -> Int { original < 0 ? 8 : original & ~2 | 8 }
    private static func shown(_ original: Int) -> Int { original >= 0 && original & 2 != 0 ? original : 18 }

    /// Deja escondidos justo esos; los que ya no están entre los elegidos vuelven a como estaban.
    func hide(_ icons: Set<SystemIcon>) throws {
        try restore(owned.subtracting(icons))
        for icon in icons.sorted(by: { $0.rawValue < $1.rawValue }) { try put(icon, Self.hidden) }
    }

    /// Los saca a la barra, también los que ya estaban quitados.
    func show() throws { for icon in owned { try put(icon, Self.shown) } }

    func restore() throws { try restore(owned) }

    private func restore(_ icons: Set<SystemIcon>) throws {
        for icon in icons {
            guard let original = originals[icon.rawValue] else { continue }
            let now = try store.read(icon) ?? -1
            // Si se ha cambiado en Ajustes del Sistema mientras tanto, manda ese cambio.
            if now != original, [Self.hidden(original), Self.shown(original)].contains(now) { try write(icon, original) }
            save(icon, nil)
        }
    }

    private func put(_ icon: SystemIcon, _ value: (Int) -> Int) throws {
        let now = try store.read(icon) ?? -1
        var original = originals[icon.rawValue] ?? now
        if now != original, ![Self.hidden(original), Self.shown(original)].contains(now) { original = now }
        save(icon, original)
        if value(original) != now { try write(icon, value(original)) }
    }

    private func write(_ icon: SystemIcon, _ value: Int) throws {
        try store.write(icon, value < 0 ? nil : value)
        guard try store.read(icon) ?? -1 == value else { throw MenuBarSwitches.Failure.notSaved }
    }

    private func save(_ icon: SystemIcon, _ original: Int?) {
        var all = originals
        guard all[icon.rawValue] != original else { return }
        all[icon.rawValue] = original
        if all.isEmpty { defaults.removeObject(forKey: Self.key) } else { defaults.set(all, forKey: Self.key) }
    }
}
