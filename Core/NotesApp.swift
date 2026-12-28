import Foundation

/// La app Notas, a través de AppleScript: es la única puerta que ofrece Apple. Todo se limita a una carpeta.
/// Nada de esto se llama desde el hilo principal: Notas puede tardar, y la primera vez macOS pregunta si se permite.
enum NotesApp {
    static let bundleID = "com.apple.Notes"

    enum Failure: Error, Equatable { case notAllowed, noFolder, noAnswer }
    struct Folder: Codable, Hashable, Sendable { let id, name: String }

    private static let field = "\u{1F}", record = "\u{1E}"

    static func folders() throws -> [Folder] {
        let rows = try run("""
            set out to ""
            repeat with f in folders of default account
                set out to out & (id of f) & fs & (name of f) & rs
            end repeat
            return out
            """)
        return rows.map { Folder(id: $0[0], name: $0[1]) }
    }

    /// La carpeta propia: se crea si no está.
    static func ownFolder(named name: String) throws -> Folder {
        let rows = try run("""
            set wanted to \(literal(name))
            if not (exists folder wanted of default account) then make new folder at default account with properties {name:wanted}
            set f to folder wanted of default account
            return (id of f) & fs & (name of f) & rs
            """)
        guard let first = rows.first else { throw Failure.noFolder }
        return Folder(id: first[0], name: first[1])
    }

    static func list(_ folder: String) throws -> [NoteBook.Listed] {
        try run("""
            if not (exists folder id \(literal(folder))) then return "missing"
            set out to ""
            set f to folder id \(literal(folder))
            set theIDs to id of notes of f
            set theDates to modification date of notes of f
            repeat with i from 1 to count of theIDs
                set out to out & (item i of theIDs) & fs & my stamp(item i of theDates) & rs
            end repeat
            return out
            """).map { .init(id: $0[0], stamp: $0[1]) }
    }

    /// Las protegidas con contraseña se saltan. De las enormes, que llevan fotos dentro, solo se trae el texto.
    static func read(_ ids: [String]) throws -> [NoteBook.Remote] {
        guard !ids.isEmpty else { return [] }
        return try run("""
            set out to ""
            repeat with theID in {\(ids.map(literal).joined(separator: ", "))}
                try
                    set n to note id (contents of theID)
                    if not (password protected of n) then set out to out & my describe(n)
                end try
            end repeat
            return out
            """).compactMap(remote)
    }

    static func create(_ content: Note.Content, in folder: String, untitled: String) throws -> NoteBook.Remote? {
        try run("""
            if not (exists folder id \(literal(folder))) then return "missing"
            set n to make new note at folder id \(literal(folder)) with properties {body:\(literal(NoteMarkup.html(content, untitled: untitled)))}
            return my describe(n)
            """).first.flatMap(remote)
    }

    /// Nulo si la nota cambió en Notas desde `stamp`, o ya no está: no se toca, y se resuelve en la siguiente vuelta.
    static func update(_ link: Note.Link, to content: Note.Content, untitled: String) throws -> NoteBook.Remote? {
        try run("""
            if not (exists note id \(literal(link.id))) then return ""
            set n to note id \(literal(link.id))
            if my stamp(modification date of n) is not \(literal(link.stamp)) then return ""
            set body of n to \(literal(NoteMarkup.html(content, untitled: untitled)))
            return my describe(n)
            """).first.flatMap(remote)
    }

    /// Va a «Eliminado», donde Notas la guarda 30 días. Solo si sigue en la carpeta: borrar una que ya está allí la elimina para siempre.
    static func delete(_ id: String, from folder: String) throws {
        _ = try run("""
            if not (exists folder id \(literal(folder))) then return ""
            if (id of notes of folder id \(literal(folder))) contains \(literal(id)) then delete note id \(literal(id))
            return ""
            """)
    }

    static func show(_ id: String) throws {
        _ = try run("""
            show note id \(literal(id))
            activate
            return ""
            """)
    }

    private static func remote(_ fields: [String]) -> NoteBook.Remote? {
        guard fields.count >= 4 else { return nil }
        if fields[2] == "plain" {
            let lines = fields[3].split(whereSeparator: \.isNewline).map(String.init)
            return .init(id: fields[0], stamp: fields[1], content: .init(title: lines.first ?? "", text: lines.dropFirst().joined(separator: "\n")), isReadOnly: true)
        }
        let parsed = NoteMarkup.parse(fields[3])
        return .init(id: fields[0], stamp: fields[1], content: parsed.content, isReadOnly: parsed.isReadOnly || fields.count > 4 && fields[4] == "yes")
    }

    static func literal(_ text: String) -> String {
        // Los separadores no pueden venir dentro del texto.
        let clean = text.filter { $0 != "\u{1F}" && $0 != "\u{1E}" }
        return "\"" + clean.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"") + "\""
    }

    /// El guion va por la entrada y no como argumento: los argumentos los puede leer cualquier otra app.
    private static func run(_ body: String) throws -> [[String]] {
        let script = """
            property fs : character id 31
            property rs : character id 30
            on stamp(d)
                return (d as «class isot» as string)
            end stamp
            on describe(n)
                tell application id "\(bundleID)"
                    set b to body of n
                    set extra to "no"
                    if (count of attachments of n) > 0 or (shared of n) then set extra to "yes"
                    if (length of b) > 200000 then return (id of n) & fs & my stamp(modification date of n) & fs & "plain" & fs & (plaintext of n) & rs
                    return (id of n) & fs & my stamp(modification date of n) & fs & "html" & fs & b & fs & extra & rs
                end tell
            end describe
            with timeout of 20 seconds
            tell application id "\(bundleID)"
            \(body)
            end tell
            end timeout
            """
        let result = try Shell.run("/usr/bin/osascript", ["-"], input: Data(script.utf8))
        guard result.status == 0 else {
            throw result.errors.contains("(-1743)") ? Failure.notAllowed : .noAnswer
        }
        let output = String(decoding: result.output, as: UTF8.self)
        if output.trimmingCharacters(in: .newlines) == "missing" { throw Failure.noFolder }
        return output.components(separatedBy: record).dropLast().map { $0.components(separatedBy: field) }
    }
}
