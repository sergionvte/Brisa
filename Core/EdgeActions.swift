import Foundation

/// Lo que hace cada borde y cada esquina del trackpad. Lo que no está, está apagado.
struct EdgeActions: Equatable, Sendable {
    /// Al deslizar. Las tres primeras avanzan con el dedo; las dos siguientes, una vez por gesto; con las ventanas se elige al levantarlo.
    enum Slide: String, CaseIterable, Sendable { case volume, brightness, seek, track, desktop, windows }
    /// Con dos toques.
    enum Tap: String, CaseIterable, Sendable { case playPause, next, previous, mute, lastWindow, missionControl, lockScreen }

    var edges: [EdgeSlide.Edge: Slide] = [:]
    var corners: [CornerTap.Corner: Tap] = [:]
    var isEmpty: Bool { edges.isEmpty && corners.isEmpty }

    static let sides = EdgeActions(edges: [.right: .volume, .left: .brightness])
    static let topAndBottom = EdgeActions(edges: [.top: .volume, .bottom: .brightness])

    private static let keys = (edges: "edgeActions", corners: "cornerActions")

    /// Antes de la 1.15 solo se elegía entre los laterales y los de arriba y abajo: se respeta lo que hubiera.
    static func load(from defaults: UserDefaults) -> EdgeActions {
        guard let edges = defaults.dictionary(forKey: keys.edges) as? [String: String] else { return defaults.bool(forKey: "edgesAreHorizontal") ? topAndBottom : sides }
        let corners = defaults.dictionary(forKey: keys.corners) as? [String: String] ?? [:]
        func read<Place: RawRepresentable<String> & Hashable, Action: RawRepresentable<String>>(_ saved: [String: String]) -> [Place: Action] {
            Dictionary(uniqueKeysWithValues: saved.compactMap { place, action in Place(rawValue: place).flatMap { place in Action(rawValue: action).map { (place, $0) } } })
        }
        return EdgeActions(edges: read(edges), corners: read(corners))
    }

    func save(to defaults: UserDefaults) {
        defaults.set(Dictionary(uniqueKeysWithValues: edges.map { ($0.rawValue, $1.rawValue) }), forKey: Self.keys.edges)
        defaults.set(Dictionary(uniqueKeysWithValues: corners.map { ($0.rawValue, $1.rawValue) }), forKey: Self.keys.corners)
    }
}
