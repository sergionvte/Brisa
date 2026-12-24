import Foundation

extension Int64 { var asSize: String { formatted(.byteCount(style: .file, spellsOutZero: false)) } }
extension UInt64 { var asMemory: String { Int64(clamping: self).formatted(.byteCount(style: .memory, spellsOutZero: false)) } }

/// "1 carpeta", "3 carpetas".
func counted(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }

/// "6.14 de 8 GB": la unidad solo se repite si cambia.
func portion(_ part: String, of total: String) -> String {
    let unit = total.lastIndex(where: \.isWhitespace).map { total[$0...] } ?? ""
    return "\(!unit.isEmpty && part.hasSuffix(unit) ? String(part.dropLast(unit.count)) : part) de \(total)"
}

/// Lo que dice la vista previa. Solo cuenta lo que de verdad pasaría: lo que se saltaría no suma.
struct PreviewText: Equatable, Sendable {
    struct Row: Sendable {
        let bytes: Int64
        var isPermanent = false
        let isSkipped: Bool
    }

    let title: String
    let line: String
    let action: String

    private static let opening = "Vista previa: todavía no se ha tocado nada."
    private static func impossible(_ action: String) -> PreviewText { .init(title: "Ahora no se puede hacer", line: opening, action: action) }

    static func cleanup(_ rows: [Row]) -> PreviewText {
        let active = rows.filter { !$0.isSkipped }, shown = active.isEmpty ? rows : active
        let trash = shown.filter { !$0.isPermanent }, permanent = shown.filter(\.isPermanent)
        let action = permanent.isEmpty ? "Mover a la papelera" : trash.isEmpty ? "Borrar para siempre" : "Limpiar y borrar"
        guard !active.isEmpty else { return impossible(action) }
        func total(_ rows: [Row]) -> String { rows.reduce(0) { $0 + $1.bytes }.asSize }
        var parts: [String] = []
        if !trash.isEmpty { parts.append("\(total(trash)) irán a la papelera") }
        if !permanent.isEmpty { parts.append("\(total(permanent)) se borrarán para siempre") }
        let recovery = permanent.isEmpty ? "Podrás recuperarlo hasta que vacíes la papelera."
            : trash.isEmpty ? "No se podrá recuperar." : "Solo podrás recuperar lo que va a la papelera."
        return .init(title: parts.joined(separator: " y "), line: "\(opening) \(recovery)", action: action)
    }

    /// `folders`: la carpeta de destino de cada elemento que se movería.
    static func organize(_ folders: [String], mode: Organizer.Mode) -> PreviewText {
        let action = "Organizar"
        guard !folders.isEmpty else { return impossible(action) }
        let what = mode == .files ? counted(folders.count, "archivo irá", "archivos irán") : counted(folders.count, "proyecto irá", "proyectos irán")
        return .init(title: "\(what) a \(counted(Set(folders).count, "carpeta", "carpetas"))",
                     line: "\(opening) No se sobrescribe nada y se puede deshacer.", action: action)
    }
}

extension CleanupReport {
    var title: String {
        var parts: [String] = []
        if trashedBytes > 0 { parts.append("\(trashedBytes.asSize) en la papelera") }
        if freedBytes > 0 { parts.append("\(freedBytes.asSize) borrados") }
        guard parts.isEmpty else { return parts.joined(separator: " y ") }
        return failures.isEmpty ? "Limpieza terminada" : "No se ha podido limpiar"
    }
    var line: String? { trashedBytes > 0 ? "Seguirán ocupando disco hasta que la vacíes." : nil }
}
