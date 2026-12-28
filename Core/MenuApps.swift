/// Qué apps enseña el menú de la barra, que solo tiene sitio para cinco: primero las que llevan rato sin usarse
/// y después las que más ocupan. Siempre queda hueco para estas, que son las que más se notan.
struct MenuApps<ID: Hashable & Sendable>: Equatable, Sendable {
    struct Item: Sendable {
        let id: ID
        let isIdle: Bool
    }
    let idle: [ID]
    let heaviest: [ID]
    var isEmpty: Bool { idle.isEmpty && heaviest.isEmpty }

    /// `items` llega de más a menos memoria.
    init(_ items: [Item]) {
        idle = items.filter(\.isIdle).prefix(3).map(\.id)
        heaviest = items.filter { !$0.isIdle }.prefix(5 - idle.count).map(\.id)
    }
}
