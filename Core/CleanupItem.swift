import Foundation

enum CleanupCategory: String, CaseIterable, Identifiable, Sendable {
    case caches, temporary, logs, xcode, simulators, runtimes, orphans, trash
    var id: Self { self }

    /// Lo que se borra sin pasar por la papelera.
    var isPermanent: Bool { self == .simulators || self == .runtimes || self == .trash }
}

struct CleanupItem: Identifiable, Hashable, Sendable {
    enum Target: Hashable, Sendable {
        case file(URL)
        case simulator(String)
        case runtime(String)
    }

    let name: String
    let detail: String
    let bytes: Int64
    let category: CleanupCategory
    let target: Target
    var blockedReason: String?
    /// Se puede quitar, pero conviene pensarlo: aparece sin marcar.
    var needsThought = false

    var id: Target { target }
    /// Lo permanente nunca viene marcado de antemano.
    var isSuggested: Bool { blockedReason == nil && !needsThought && !category.isPermanent }
}

struct RunningApp: Hashable, Sendable {
    let bundleID: String
    let name: String

    /// ¿La carpeta pertenece a una app abierta, a un auxiliar o a su actualizador?
    static func owns(folder: String, in running: [RunningApp]) -> Bool {
        let folder = folder.lowercased()
        return running.contains { app in
            // "com.google.Chrome" guarda en la carpeta del fabricante, "Google".
            if app.bundleID.lowercased().split(separator: ".").dropFirst().first.map(String.init) == folder { return true }
            return [app.bundleID, app.name].map { $0.lowercased() }.contains { key in
                !key.isEmpty && (folder == key || [".", "-", " ", "_"].contains { folder.hasPrefix(key + $0) })
            }
        }
    }
}
