import Foundation

/// Los interruptores de Ajustes del Sistema → Barra de menús → «Permitir en la barra de menús», uno por app.
/// macOS los guarda como una lista en la que se alternan la app y lo que sabe de ella. Lo que Brisa no entiende lo deja como está.
struct MenuBarSwitches {
    enum Failure: Error { case unreadable, notSaved }

    private var list: [Any]

    init(_ data: Data) throws {
        guard let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [Any], list.count.isMultiple(of: 2) else { throw Failure.unreadable }
        self.list = list
    }

    func data() throws -> Data { try PropertyListSerialization.data(fromPropertyList: list, format: .binary, options: 0) }

    /// Por identificador de app: si su icono puede salir en la barra.
    var states: [String: Bool] {
        var states: [String: Bool] = [:]
        for index in stride(from: 0, to: list.count, by: 2) {
            guard let id = Self.id(list[index]), let isAllowed = (list[index + 1] as? [String: Any])?["isAllowed"] as? Bool else { continue }
            states[id] = isAllowed
        }
        return states
    }

    mutating func set(_ ids: Set<String>, isAllowed: Bool) {
        for index in stride(from: 0, to: list.count, by: 2) {
            guard let id = Self.id(list[index]), ids.contains(id), var value = list[index + 1] as? [String: Any], value["isAllowed"] is Bool else { continue }
            value["isAllowed"] = isAllowed
            list[index + 1] = value
        }
    }

    private static func id(_ key: Any) -> String? { ((key as? [String: Any])?["bundle"] as? [String: Any])?["_0"] as? String }
}

/// Dónde están esos interruptores. macOS protege la carpeta: hay que elegirla una vez en una ventana suya.
struct MenuBarStore: Sendable {
    static let folder = URL.homeDirectory.appending(path: "Library/Group Containers/group.com.apple.controlcenter", directoryHint: .isDirectory)

    var read: @Sendable () throws -> Data
    var write: @Sendable (Data) throws -> Void

    /// Pasa por el servicio de preferencias, como Ajustes del Sistema: así la barra se entera al momento.
    static let system = MenuBarStore {
        let store = Container()
        guard let copy: Container.Copy = Spaces.symbol("_CFPreferencesCopyValueWithContainer", in: Container.library), store.sync(),
              let data = copy(store.key, store.app, store.user, store.host, store.path)?.takeRetainedValue() as? Data else { throw MenuBarSwitches.Failure.unreadable }
        return data
    } write: { data in
        let store = Container()
        guard let put: Container.Put = Spaces.symbol("_CFPreferencesSetValueWithContainer", in: Container.library) else { throw MenuBarSwitches.Failure.notSaved }
        put(store.key, data as CFData, store.app, store.user, store.host, store.path)
        guard store.sync() else { throw MenuBarSwitches.Failure.notSaved }
    }

    private struct Container {
        typealias Copy = @convention(c) (CFString, CFString, CFString, CFString, CFString) -> Unmanaged<CFPropertyList>?
        typealias Put = @convention(c) (CFString, CFPropertyList?, CFString, CFString, CFString, CFString) -> Void
        typealias Sync = @convention(c) (CFString, CFString, CFString, CFString) -> Bool
        static let library = "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"
        let key = "trackedApplications" as CFString, app = "group.com.apple.controlcenter" as CFString
        let user = kCFPreferencesCurrentUser, host = kCFPreferencesAnyHost
        let path = MenuBarStore.folder.standardizedFileURL.path as CFString

        func sync() -> Bool {
            guard let sync: Sync = Spaces.symbol("_CFPreferencesSynchronizeWithContainer", in: Self.library) else { return false }
            return sync(app, user, host, path)
        }
    }
}

/// Esconde los iconos elegidos y los devuelve. Antes de apagar un interruptor lo apunta en disco: si Brisa se cierra de golpe,
/// al volver a abrirla sabe cuáles apagó ella. Los que estaban apagados de antes no los toca.
struct MenuBarHider {
    static let key = "menuBarHidden"
    var store: MenuBarStore
    let defaults: UserDefaults

    /// Los que ha apagado Brisa y siguen pendientes de volver.
    var owned: Set<String> { Set(defaults.stringArray(forKey: Self.key) ?? []) }

    func states() throws -> [String: Bool] { try MenuBarSwitches(store.read()).states }

    /// Deja escondidos justo esos: los que ya no están entre los elegidos vuelven.
    func hide(_ ids: Set<String>) throws {
        var switches = try MenuBarSwitches(store.read())
        let states = switches.states, owned = owned
        let new = ids.filter { states[$0] == true }, back = owned.subtracting(ids).filter { states[$0] == false }
        save(owned.union(new))
        if !new.isEmpty || !back.isEmpty {
            switches.set(new, isAllowed: false)
            switches.set(back, isAllowed: true)
            try write(switches, expecting: new, back)
        }
        save(owned.intersection(ids).union(new))
    }

    func show() throws {
        let owned = owned
        guard !owned.isEmpty else { return }
        var switches = try MenuBarSwitches(store.read())
        let states = switches.states, back = owned.filter { states[$0] == false }
        if !back.isEmpty {
            switches.set(back, isAllowed: true)
            try write(switches, expecting: [], back)
        }
        save([])
    }

    private func write(_ switches: MenuBarSwitches, expecting off: Set<String>, _ on: Set<String>) throws {
        try store.write(switches.data())
        let states = try states()
        guard off.allSatisfy({ states[$0] == false }), on.allSatisfy({ states[$0] == true }) else { throw MenuBarSwitches.Failure.notSaved }
    }

    private func save(_ ids: Set<String>) {
        guard ids != owned else { return }
        defaults.set(ids.sorted(), forKey: Self.key)
    }
}
