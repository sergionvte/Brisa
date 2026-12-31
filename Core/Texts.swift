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

/// "3 archivos irán a 2 carpetas". `folders`: la de destino de cada elemento que se movería.
func organizeTitle(_ folders: [String], mode: Organizer.Mode) -> String {
    guard !folders.isEmpty else { return String(localized: "Ahora no se puede hacer") }
    let what = mode == .files ? counted(folders.count, String(localized: "archivo irá"), String(localized: "archivos irán")) : counted(folders.count, String(localized: "proyecto irá"), String(localized: "proyectos irán"))
    return String(localized: "\(what) a \(counted(Set(folders).count, String(localized: "carpeta"), String(localized: "carpetas")))")
}

extension Organizer.Applied {
    func title(_ mode: Organizer.Mode) -> String {
        guard moved > 0 else { return String(localized: "No se pudo ordenar") }
        return mode == .files ? counted(moved, String(localized: "archivo ordenado"), String(localized: "archivos ordenados"))
            : counted(moved, String(localized: "proyecto ordenado"), String(localized: "proyectos ordenados"))
    }
}

extension Organizer.Restored {
    var title: String {
        if moved > 0, moved < total { return String(localized: "Han vuelto \(moved) de \(total)") }
        if !failures.isEmpty { return String(localized: "No ha podido volver nada") }
        return missing.isEmpty ? String(localized: "Deshecho") : String(localized: "No quedaba nada que devolver")
    }
    /// Dónde buscar lo que falta.
    var missingTitle: String {
        lookIn.isEmpty ? String(localized: "Ya no estaban donde los dejó Brisa:") : String(localized: "Ya no estaban donde los dejó Brisa. Si cambiaron de nombre, siguen en \(lookIn.formatted(.list(type: .or))):")
    }
    var renamedLines: [String] { renamed.map { String(localized: "\($0.old) ahora se llama \($0.new)") } }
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
