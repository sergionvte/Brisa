import Foundation

/// Qué utilidades salen en el panel de la barra de menús y en qué orden. Con sus nombres en clave, que son los que se guardan.
struct MenuTools: Equatable, Sendable {
    /// Dos filas de cuatro: una tercera taparía lo de abajo.
    static let limit = 8
    private(set) var ids: [String]

    /// Lo guardado manda, aunque sea no querer ninguna. Las repetidas o que ya no existen se saltan.
    init(saved: [String]?, all: [String], usual: [String]) {
        var seen: Set<String> = []
        ids = Array((saved ?? usual).filter { all.contains($0) && seen.insert($0).inserted }.prefix(Self.limit))
    }

    var isFull: Bool { ids.count >= Self.limit }
    func contains(_ id: String) -> Bool { ids.contains(id) }

    /// Las nuevas van al final. Con el panel lleno no entra ninguna más.
    mutating func set(_ id: String, _ isIn: Bool) {
        if !isIn { ids.removeAll { $0 == id } } else if !isFull && !contains(id) { ids.append(id) }
    }
    mutating func move(_ id: String, to index: Int) {
        guard let from = ids.firstIndex(of: id) else { return }
        ids.remove(at: from)
        ids.insert(id, at: min(max(index, 0), ids.count))
    }
}
