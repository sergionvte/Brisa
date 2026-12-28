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
