import Foundation

extension Int64 { var asSize: String { formatted(.byteCount(style: .file, spellsOutZero: false)) } }
extension UInt64 { var asMemory: String { Int64(clamping: self).formatted(.byteCount(style: .memory, spellsOutZero: false)) } }

/// "1 carpeta", "3 carpetas".
func counted(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }

/// "6.14 de 8 GB": la unidad solo se repite si cambia.
func portion(_ part: String, of total: String) -> String {
    let unit = total.lastIndex(where: \.isWhitespace).map { total[$0...] } ?? ""
    let short = !unit.isEmpty && part.hasSuffix(unit) ? String(part.dropLast(unit.count)) : part
    return String(localized: "\(short) de \(total)")
}

/// Lo que dice la vista previa. Solo cuenta lo que de verdad pasaría: lo que se saltaría no suma.
struct PreviewText: Equatable, Sendable {
    struct Row: Sendable {
        let bytes: Int64
        var fate = CleanupFate.trashed
        let isSkipped: Bool
    }

    let title: String
    let line: String
    let action: String

    private static let opening = String(localized: "Vista previa: todavía no se ha tocado nada.")
    private static func impossible(_ action: String) -> PreviewText { .init(title: String(localized: "Ahora no se puede hacer"), line: opening, action: action) }

    static func cleanup(_ rows: [Row]) -> PreviewText {
        let active = rows.filter { !$0.isSkipped }, shown = active.isEmpty ? rows : active
        func total(_ fates: CleanupFate...) -> String { shown.filter { fates.contains($0.fate) }.reduce(0) { $0 + $1.bytes }.asSize }
        let has = Set(shown.map(\.fate)), freed = total(.freed, .lost), trashed = total(.trashed)
        let action = has.contains(.lost) ? String(localized: "Borrar para siempre") : has.contains(.freed) ? String(localized: "Liberar \(freed)") : String(localized: "Mover a la papelera")
        guard !active.isEmpty else { return impossible(action) }
        guard has != [.trashed] else {
            return .init(title: String(localized: "\(trashed) irán a la papelera"), line: String(localized: "Podrás recuperarlo hasta que vacíes la papelera."), action: action)
        }
        var lines = [has.contains(.lost) ? String(localized: "No se podrá recuperar.") : String(localized: "Tu Mac ya no lo necesita. Se borra al momento, sin pasar por la papelera.")]
        if has.contains(.trashed) { lines.append(String(localized: "Otros \(trashed) irán a la papelera.")) }
        return .init(title: String(localized: "Vas a liberar \(freed)"), line: lines.joined(separator: " "), action: action)
    }

    /// `folders`: la carpeta de destino de cada elemento que se movería.
    static func organize(_ folders: [String], mode: Organizer.Mode) -> PreviewText {
        let action = String(localized: "Organizar")
        guard !folders.isEmpty else { return impossible(action) }
        let what = mode == .files ? counted(folders.count, String(localized: "archivo irá"), String(localized: "archivos irán")) : counted(folders.count, String(localized: "proyecto irá"), String(localized: "proyectos irán"))
        return .init(title: String(localized: "\(what) a \(counted(Set(folders).count, String(localized: "carpeta"), String(localized: "carpetas")))"),
                     line: String(localized: "\(opening) No se sobrescribe nada y se puede deshacer."), action: action)
    }
}

extension CleanupReport {
    var title: String {
        if freedBytes > 0 { return String(localized: "Has liberado \(freedBytes.asSize)") }
        if trashedBytes > 0 { return String(localized: "\(trashedBytes.asSize) en la papelera") }
        return failures.isEmpty ? String(localized: "Limpieza terminada") : String(localized: "No se ha podido limpiar")
    }
    var line: String? {
        guard trashedBytes > 0 else { return nil }
        return freedBytes > 0 ? String(localized: "Otros \(trashedBytes.asSize) están en la papelera y ocuparán disco hasta que la vacíes.") : String(localized: "Seguirán ocupando disco hasta que la vacíes.")
    }
}
