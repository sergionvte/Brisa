import Foundation

/// Reparto de lo encontrado, elemento a elemento: una categoría puede salir en varias partes.
struct CleanupSplit: Sendable {
    /// Seguro y ya marcado.
    var ready: [CleanupItem] = []
    /// Se puede quitar, pero conviene mirarlo antes.
    var review: [CleanupItem] = []
    var blocked: [CleanupItem] = []

    init(_ items: [CleanupItem] = []) {
        for item in items {
            if item.blockedReason != nil { blocked.append(item) } else if item.isSuggested { ready.append(item) } else { review.append(item) }
        }
    }
}

extension Sequence<CleanupItem> {
    var bytes: Int64 { reduce(0) { $0 + $1.bytes } }
}

/// Orden congelado: lo conocido no se mueve, lo que ya no está desaparece y lo nuevo va al final.
func keepingOrder<Item: Identifiable>(_ items: [Item], _ order: [Item.ID]) -> [Item] {
    let current = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }, known = Set(order)
    return order.compactMap { current[$0] } + items.filter { !known.contains($0.id) }
}
