import Foundation

/// Lo que pasaría con lo marcado, calculado con lo que ya se sabe y sin tocar el disco.
struct CleanupPlan: Equatable, Sendable {
    struct Line: Hashable, Sendable {
        let label: String
        let bytes: Int64
    }
    /// Lo que conviene leer antes de pulsar, con sus nombres.
    struct Risk: Equatable, Sendable {
        struct Row: Identifiable, Equatable, Sendable {
            let id: String
            let name: String
            var detail: String?
            let bytes: Int64
        }
        let title: String
        /// De más a menos tamaño.
        let rows: [Row]
        /// No tiene vuelta atrás.
        let isDanger: Bool
        /// Lo que hay que aceptar para continuar.
        let promise: String
        var bytes: Int64 { rows.reduce(0) { $0 + $1.bytes } }

        init?(_ title: String, _ rows: [Row], isDanger: Bool, promise: (Int) -> String) {
            guard !rows.isEmpty else { return nil }
            (self.title, self.rows, self.isDanger, self.promise) = (title, rows.sorted { $0.bytes > $1.bytes }, isDanger, promise(rows.count))
        }
    }

    /// Lo que gana el disco al momento. Lo que va a la papelera no cuenta: sigue ocupando hasta vaciarla.
    let freed: Int64
    let trashed: Int64
    let lines: [Line]
    let risks: [Risk]
    let action: String

    var title: String? { freed == 0 ? String(localized: "\(trashed.asSize) irán a la papelera") : nil }
    var note: String {
        if freed == 0 { return String(localized: "Se puede recuperar hasta que vacíes la papelera. El espacio se libera entonces.") }
        return trashed == 0 ? String(localized: "Se borra al momento, sin pasar por la papelera. Brisa no lo puede devolver.") : String(localized: "Lo que va a la papelera se puede recuperar; lo demás se borra al momento.")
    }
    var isDanger: Bool { risks.contains(where: \.isDanger) }

    /// Nulo sin nada marcado.
    init?(items: [CleanupItem]) {
        guard !items.isEmpty else { return nil }
        func rows(_ belongs: (CleanupItem) -> Bool) -> [Risk.Row] { items.filter(belongs).map { .init(id: "\($0.target)", name: $0.name, bytes: $0.bytes) } }
        func total(_ fate: CleanupFate) -> Int64 { items.filter { $0.fate == fate }.bytes }
        let fates = Set(items.map(\.fate)), lost = total(.lost)
        (freed, trashed) = (total(.freed) + lost, total(.trashed))
        // Solo dos destinos: lo que las apps vuelven a crear también se borra del todo.
        lines = fates == [.trashed] ? [] : [.init(label: String(localized: "No se puede recuperar"), bytes: freed)]
            + (fates.contains(.trashed) ? [.init(label: String(localized: "Irá a la papelera"), bytes: trashed)] : [])
        risks = [
            Risk(String(localized: "Se pierde para siempre"), rows { $0.fate == .lost }, isDanger: true) {
                $0 == 1 ? String(localized: "Entiendo que ese elemento no se podrá recuperar") : String(localized: "Entiendo que \($0) elementos no se podrán recuperar")
            },
            Risk(String(localized: "Puede haber datos tuyos"), rows { $0.category == .orphans }, isDanger: false) { _ in String(localized: "He comprobado que no necesito los datos de esas apps") },
        ].compactMap(\.self)
        action = fates.contains(.lost) ? String(localized: "Borrar para siempre") : fates.contains(.freed) ? String(localized: "Borrar \(freed.asSize)") : String(localized: "Mover a la papelera")
    }

    /// Las carpetas de proyectos van siempre a la papelera, pero un `.git` se lleva el historial.
    init?(folders: [DevFolder], name: (DevFolder) -> String) {
        guard !folders.isEmpty else { return nil }
        let git = folders.filter(\.isGit)
        func total(_ folders: [DevFolder]) -> Int64 { folders.reduce(0) { $0 + ($1.bytes ?? 0) } }
        (freed, trashed) = (0, total(folders))
        lines = git.count == folders.count ? [] : [.init(label: String(localized: "Se puede volver a crear"), bytes: trashed - total(git))]
        // Nombra lo que se perdería de verdad: trabajo que no está en ningún otro sitio.
        let unsaved = git.filter { $0.git?.hasUnsavedWork == true }.map { $0.url.deletingLastPathComponent().lastPathComponent }
        risks = [Risk(String(localized: "Pierde su historial"), git.map { .init(id: $0.url.path, name: name($0), detail: $0.git?.summary, bytes: $0.bytes ?? 0) }, isDanger: true) { count in
            unsaved.isEmpty ? String(localized: "Entiendo que dejo \(counted(count, String(localized: "proyecto"), String(localized: "proyectos"))) sin historial en este Mac")
                : String(localized: "Entiendo que perderé trabajo que no está subido a ningún sitio en: \(unsaved.formatted(.list(type: .and)))")
        }].compactMap(\.self)
        action = String(localized: "Mover a la papelera")
    }
}

extension Cleaner {
    /// El simulacro, elemento a elemento: lo que hoy no se podría limpiar y por qué. Se pasa justo antes de borrar.
    static func problems(_ items: [CleanupItem], policy: SafetyPolicy, orphans: Orphans?, running: [RunningApp]) -> [CleanupItem.ID: String] {
        let cleaner = Cleaner(policy: policy, operations: .dryRun, orphans: orphans)
        return items.reduce(into: [:]) { result, item in result[item.id] = cleaner.run([item], running: running).failures.first?.message }
    }
}

extension GitState {
    var summary: String {
        if isUnknown { return String(localized: "Git no responde: no sé si está todo subido") }
        var parts: [String] = []
        if changes > 0 { parts.append(changes == 1 ? String(localized: "1 archivo con cambios") : String(localized: "\(changes) archivos con cambios")) }
        if !hasRemote { parts.append(String(localized: "sin copia en un servidor")) } else if unpushed > 0 { parts.append(unpushed == 1 ? String(localized: "1 commit sin subir") : String(localized: "\(unpushed) commits sin subir")) }
        if stashes > 0 { parts.append(stashes == 1 ? String(localized: "1 cambio guardado (stash)") : String(localized: "\(stashes) cambios guardados (stash)")) }
        return parts.isEmpty ? String(localized: "Todo subido") : parts.joined(separator: ", ").capitalizedFirst
    }
}
private extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
