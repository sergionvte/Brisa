import Foundation

/// Lo que hace cada borde y cada esquina del trackpad. Lo que no está, está apagado.
struct EdgeActions: Equatable, Sendable {
    /// Al deslizar. Cambiar de canción y de escritorio van una vez por gesto; con las ventanas, lo copiado y el temporizador se elige al levantar el dedo; las demás avanzan con él.
    enum Slide: String, CaseIterable, Sendable {
        case volume, brightness, keyboardLight, seek, track, tabs, windows, desktop, scroll, undo, cursor, clips, timer
        /// Lo que hay que deslizar para cada paso, de 0 a 1. Pasarse de pestaña molesta más que pasarse de volumen.
        fileprivate var step: Double {
            switch self {
            case .tabs, .undo: 0.08
            // Lo copiado, las 30 cosas en un borde.
            case .cursor, .clips: 0.03
            default: EdgeSlide.step
            }
        }
    }
    /// Cuánto cunde el dedo.
    enum Speed: String, CaseIterable, Sendable {
        case slow, normal, fast
        fileprivate var factor: Double { switch self { case .slow: 0.6; case .normal: 1; case .fast: 1.6 } }
    }
    /// Con dos toques, o al entrar desde un borde.
    enum Tap: String, CaseIterable, Sendable { case playPause, next, previous, mute, lastWindow, missionControl, lockScreen, notes }

    /// Lo que cambia en una app: hacer otra cosa o nada. Lo que no está sigue como en todas.
    enum Choice<Action: Hashable & Sendable>: Hashable, Sendable {
        case off, does(Action)
        var action: Action? { if case .does(let action) = self { action } else { nil } }
    }
    struct App: Equatable, Identifiable, Sendable {
        /// Su identificador en macOS.
        let id: String
        /// Por si ya no está instalada.
        var name: String
        var edges: [EdgeSlide.Edge: Choice<Slide>] = [:]
        var corners: [CornerTap.Corner: Choice<Tap>] = [:]
    }

    var edges: [EdgeSlide.Edge: Slide] = [:]
    var corners: [CornerTap.Corner: Tap] = [:]
    /// Al entrar rápido desde el borde hacia el centro. En pruebas: igual en todas las apps.
    var flicks: [EdgeSlide.Edge: Tap] = [:]
    var speed = Speed.normal
    /// En el orden en que se añadieron.
    var apps: [App] = []
    /// Recorrer un borde entero mueve unas tres pantallas.
    var scrollPoints: Double { 3000 * speed.factor }
    var steps: [EdgeSlide.Edge: Double] { edges.mapValues { $0.step / speed.factor } }
    var isEmpty: Bool { slides.isEmpty && taps.isEmpty && flicks.isEmpty }
    /// ¿Hace algo que antes no hacía? Quitar una app o apagar una zona no cuenta.
    func adds(to old: EdgeActions) -> Bool {
        func all(_ actions: EdgeActions) -> Set<String> {
            func read(_ edges: [EdgeSlide.Edge: Slide], _ corners: [CornerTap.Corner: Tap], _ place: String) -> [String] {
                edges.map { "\(place) \($0.rawValue) \($1.rawValue)" } + corners.map { "\(place) \($0.rawValue) \($1.rawValue)" }
            }
            return Set(read(actions.edges, actions.corners, "") + actions.flicks.map { "> \($0.rawValue) \($1.rawValue)" }
                + actions.apps.flatMap { read($0.edges.compactMapValues(\.action), $0.corners.compactMapValues(\.action), $0.id) })
        }
        return !all(self).isSubset(of: all(old))
    }
    /// Lo que se usa en alguna app.
    var slides: Set<Slide> { Set(edges.values).union(apps.flatMap { $0.edges.values.compactMap(\.action) }) }
    var taps: Set<Tap> { Set(corners.values).union(apps.flatMap { $0.corners.values.compactMap(\.action) }) }

    /// Lo que toca con esa app delante.
    func resolved(for app: String?) -> EdgeActions {
        var result = self
        result.apps = []
        guard let app = apps.first(where: { $0.id == app }) else { return result }
        for (edge, choice) in app.edges { result.edges[edge] = choice.action }
        for (corner, choice) in app.corners { result.corners[corner] = choice.action }
        return result
    }

    static let sides = EdgeActions(edges: [.right: .volume, .left: .brightness])
    static let topAndBottom = EdgeActions(edges: [.top: .volume, .bottom: .brightness])

    private static let keys = (edges: "edgeActions", corners: "cornerActions", flicks: "inwardActions", speed: "edgeSpeed", apps: "edgeApps")

    /// Antes de la 1.15 solo se elegía entre los laterales y los de arriba y abajo: se respeta lo que hubiera.
    static func load(from defaults: UserDefaults) -> EdgeActions {
        guard defaults.dictionary(forKey: keys.edges) is [String: String] else { return defaults.bool(forKey: "edgesAreHorizontal") ? topAndBottom : sides }
        func read<Place: RawRepresentable<String> & Hashable, Action: RawRepresentable<String>>(_ key: String) -> [Place: Action] {
            Dictionary(uniqueKeysWithValues: (defaults.dictionary(forKey: key) as? [String: String] ?? [:]).compactMap { place, action in Place(rawValue: place).flatMap { place in Action(rawValue: action).map { (place, $0) } } })
        }
        return EdgeActions(edges: read(keys.edges), corners: read(keys.corners), flicks: read(keys.flicks), speed: defaults.string(forKey: keys.speed).flatMap(Speed.init) ?? .normal,
                           apps: (defaults.array(forKey: keys.apps) as? [[String: Any]] ?? []).compactMap(App.init))
    }

    func save(to defaults: UserDefaults) {
        defaults.set(Dictionary(uniqueKeysWithValues: edges.map { ($0.rawValue, $1.rawValue) }), forKey: Self.keys.edges)
        defaults.set(Dictionary(uniqueKeysWithValues: corners.map { ($0.rawValue, $1.rawValue) }), forKey: Self.keys.corners)
        defaults.set(Dictionary(uniqueKeysWithValues: flicks.map { ($0.rawValue, $1.rawValue) }), forKey: Self.keys.flicks)
        defaults.set(speed.rawValue, forKey: Self.keys.speed)
        defaults.set(apps.map(\.saved), forKey: Self.keys.apps)
    }
}

private extension EdgeActions.App {
    private static let off = "off"

    /// Lo que no se entienda, quizá de una versión más nueva, queda como en todas.
    init?(saved: [String: Any]) {
        guard let id = saved["id"] as? String else { return nil }
        func read<Place: RawRepresentable<String> & Hashable, Action: RawRepresentable<String>>(_ key: String) -> [Place: EdgeActions.Choice<Action>] {
            Dictionary(uniqueKeysWithValues: (saved[key] as? [String: String] ?? [:]).compactMap { place, action in
                guard let place = Place(rawValue: place) else { return nil }
                if action == Self.off { return (place, .off) }
                return Action(rawValue: action).map { (place, .does($0)) }
            })
        }
        self.init(id: id, name: saved["name"] as? String ?? id, edges: read("edges"), corners: read("corners"))
    }

    var saved: [String: Any] {
        func write<Place: RawRepresentable<String>, Action: RawRepresentable<String>>(_ choices: [Place: EdgeActions.Choice<Action>]) -> [String: String] {
            Dictionary(uniqueKeysWithValues: choices.map { ($0.rawValue, $1.action?.rawValue ?? Self.off) })
        }
        return ["id": id, "name": name, "edges": write(edges), "corners": write(corners)]
    }
}
