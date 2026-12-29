import Foundation

/// Lo que hace cada borde y cada esquina del trackpad. Lo que no está, está apagado.
struct EdgeActions: Equatable, Sendable {
    /// Al deslizar. Cambiar de canción y de escritorio van una vez por gesto; con las ventanas se elige al levantar el dedo; las demás avanzan con él.
    enum Slide: String, CaseIterable, Sendable {
        case volume, brightness, keyboardLight, seek, track, tabs, windows, desktop, scroll, undo, cursor
        /// Lo que hay que deslizar para cada paso, de 0 a 1. Pasarse de pestaña molesta más que pasarse de volumen.
        fileprivate var step: Double {
            switch self {
            case .tabs, .undo: 0.08
            case .cursor: 0.03
            default: EdgeSlide.step
            }
        }
    }
    /// Cuánto cunde el dedo.
    enum Speed: String, CaseIterable, Sendable {
        case slow, normal, fast
        fileprivate var factor: Double { switch self { case .slow: 0.6; case .normal: 1; case .fast: 1.6 } }
    }
    /// Con dos toques.
    enum Tap: String, CaseIterable, Sendable { case playPause, next, previous, mute, lastWindow, missionControl, lockScreen }

    var edges: [EdgeSlide.Edge: Slide] = [:]
    var corners: [CornerTap.Corner: Tap] = [:]
    var speed = Speed.normal
    /// Recorrer un borde entero mueve unas tres pantallas.
    var scrollPoints: Double { 3000 * speed.factor }
    var steps: [EdgeSlide.Edge: Double] { edges.mapValues { $0.step / speed.factor } }
    var isEmpty: Bool { edges.isEmpty && corners.isEmpty }

    static let sides = EdgeActions(edges: [.right: .volume, .left: .brightness])
    static let topAndBottom = EdgeActions(edges: [.top: .volume, .bottom: .brightness])

    private static let keys = (edges: "edgeActions", corners: "cornerActions", speed: "edgeSpeed")

    /// Antes de la 1.15 solo se elegía entre los laterales y los de arriba y abajo: se respeta lo que hubiera.
    static func load(from defaults: UserDefaults) -> EdgeActions {
        guard let edges = defaults.dictionary(forKey: keys.edges) as? [String: String] else { return defaults.bool(forKey: "edgesAreHorizontal") ? topAndBottom : sides }
        let corners = defaults.dictionary(forKey: keys.corners) as? [String: String] ?? [:]
        func read<Place: RawRepresentable<String> & Hashable, Action: RawRepresentable<String>>(_ saved: [String: String]) -> [Place: Action] {
            Dictionary(uniqueKeysWithValues: saved.compactMap { place, action in Place(rawValue: place).flatMap { place in Action(rawValue: action).map { (place, $0) } } })
        }
        return EdgeActions(edges: read(edges), corners: read(corners), speed: defaults.string(forKey: keys.speed).flatMap(Speed.init) ?? .normal)
    }

    func save(to defaults: UserDefaults) {
        defaults.set(Dictionary(uniqueKeysWithValues: edges.map { ($0.rawValue, $1.rawValue) }), forKey: Self.keys.edges)
        defaults.set(Dictionary(uniqueKeysWithValues: corners.map { ($0.rawValue, $1.rawValue) }), forKey: Self.keys.corners)
        defaults.set(speed.rawValue, forKey: Self.keys.speed)
    }
}
