/// Las apps abiertas en dos grupos: las que llevan rato sin usarse y las demás, por memoria. Los comparten la ventana,
/// que las enseña todas, y el panel de la barra, que solo tiene sitio para unas pocas.
struct AppGroups<ID: Hashable & Sendable>: Equatable, Sendable {
    struct Item: Sendable {
        let id: ID
        let isIdle: Bool
    }
    let idle: [ID]
    private(set) var rest: [ID]
    var isEmpty: Bool { idle.isEmpty && rest.isEmpty }

    /// `items` llega de más a menos memoria. Con `limit`, las paradas ocupan como mucho tres huecos:
    /// siempre queda sitio para las que más ocupan, que son las que más se notan.
    init(_ items: [Item], limit: Int? = nil) {
        idle = items.filter(\.isIdle).prefix(limit == nil ? items.count : 3).map(\.id)
        rest = items.filter { !$0.isIdle }.prefix((limit ?? items.count + idle.count) - idle.count).map(\.id)
    }

    /// Orden congelado: nada cambia de sitio ni de grupo, y lo nuevo va al final.
    mutating func append(_ ids: [ID]) {
        let known = Set(idle + rest)
        rest += ids.filter { !known.contains($0) }
    }
}
