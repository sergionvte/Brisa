import Foundation

enum CleanupCategory: String, CaseIterable, Identifiable, Sendable {
    case caches, temporary, logs, xcode, simulators, runtimes, orphans, trash
    var id: Self { self }
}

/// Qué pasa con lo que se limpia.
enum CleanupFate: Sendable {
    /// Se borra al momento: las apps lo vuelven a crear o ya no le sirve a nadie.
    case freed
    /// Va a la papelera: ocupa disco hasta vaciarla.
    case trashed
    /// Se borra para siempre y puede ser algo tuyo.
    case lost
}

struct CleanupItem: Identifiable, Hashable, Sendable {
    enum Target: Hashable, Sendable {
        case file(URL)
        case simulator(String)
        case runtime(String)
    }

    var name: String
    var detail: String
    let bytes: Int64
    let category: CleanupCategory
    let target: Target
    var blockedReason: String?
    /// Se puede quitar, pero conviene pensarlo: aparece sin marcar.
    var needsThought = false

    var id: Target { target }
    var fate: CleanupFate {
        switch category {
        case .simulators, .runtimes, .trash: .lost
        case .caches, .logs, .xcode: needsThought ? .trashed : .freed
        case .temporary, .orphans: .trashed
        }
    }
    /// Mientras no se vacíe la papelera.
    var isRecoverable: Bool { fate == .trashed }
    /// Solo viene marcado lo que se libera sin riesgo: así la cifra de Inicio es la que se recupera.
    var isSuggested: Bool { blockedReason == nil && !needsThought && fate == .freed }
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
            // Y Brave ("com.brave.Browser"), en "BraveSoftware".
            if folder == "bravesoftware", app.bundleID.lowercased().hasPrefix("com.brave.") { return true }
            return [app.bundleID, app.name].map { $0.lowercased() }.contains { key in
                !key.isEmpty && (folder == key || [".", "-", " ", "_"].contains { folder.hasPrefix(key + $0) })
            }
        }
    }
}
