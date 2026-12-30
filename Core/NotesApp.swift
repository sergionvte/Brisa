import Foundation

/// La app Notas, a través de AppleScript: es la única puerta que ofrece Apple. Todo se limita a una carpeta.
/// Nada de esto se llama desde el hilo principal: Notas puede tardar, y la primera vez macOS pregunta si se permite.
enum NotesApp {
    static let bundleID = "com.apple.Notes"

    enum Failure: Error, Equatable { case notAllowed, noFolder, noAnswer }
    struct Folder: Codable, Hashable, Sendable { let id, name: String }

    /// Hasta dónde se puede llegar con las casillas, que piden tener la nota abierta en Notas.
    /// `shown`: la persona está en Notas; solo si es la nota que tiene delante, para no cambiársela.
    /// `locked`: con la pantalla bloqueada macOS no deja; lo que lleve casillas espera.
    enum Boxes: Sendable { case unavailable, locked, shown, free }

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

    /// Es lo que más se repite, así que se pregunta sin lanzar `osascript`, que gasta unas treinta veces más. Ante cualquier duda, el guion.
    static func list(_ folder: String) throws -> [NoteBook.Listed] {
        try quickList(folder) ?? slowList(folder)
    }

    private static func quickList(_ folder: String) -> [NoteBook.Listed]? {
        let notes = NotesEvents.every("note", of: NotesEvents.folder(folder))
        guard let ids = NotesEvents.list("ID  ", of: notes), let dates = NotesEvents.list("asmo", of: notes), ids.count == dates.count else { return nil }
        let clock = clock()
        let listed = zip(ids, dates).compactMap { id, date in
            id.stringValue.flatMap { id in date.dateValue.map { NoteBook.Listed(id: id, stamp: clock.string(from: $0)) } }
        }
        return listed.count == ids.count ? listed : nil
    }

    /// Igual que `stamp` en el guion: las dos formas tienen que dar la misma marca.
    private static func clock() -> DateFormatter {
        let clock = DateFormatter()
        (clock.locale, clock.dateFormat) = (Locale(identifier: "en_US_POSIX"), "yyyy-MM-dd'T'HH:mm:ss")
        return clock
    }
    private static func stamp(_ id: String) -> String? {
        NotesEvents.get("asmo", of: NotesEvents.note(id))?.dateValue.map(clock().string)
    }

    /// Lo mismo que `describe` en el guion. Las que llevan fotos se dejan para él: su texto las trae dentro y ocuparían memoria aquí.
    private static func quickDescribe(_ id: String) -> [String]? {
        let note = NotesEvents.note(id)
        // Notas atiende una pregunta por fotograma: todas las propiedades van en una.
        guard NotesEvents.list("ID  ", of: NotesEvents.every("atts", of: note))?.isEmpty == true, let all = NotesEvents.all(of: note),
              all("pwpr")?.booleanValue == false, let shared = all("shrd")?.booleanValue, let body = all("body")?.stringValue, body.utf8.count <= 200_000,
              let stamp = all("asmo")?.dateValue.map(clock().string) else { return nil }
        return [id, stamp, "html", body, shared ? "yes" : "no"]
    }

    private static func slowList(_ folder: String) throws -> [NoteBook.Listed] {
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
    static func read(_ ids: [String], boxes: Boxes) throws -> [NoteBook.Remote] {
        guard !ids.isEmpty else { return [] }
        var rows = ids.compactMap(quickDescribe)
        let quick = Set(rows.map { $0[0] }), rest = ids.filter { !quick.contains($0) }
        if !rest.isEmpty { rows += try run("""
            set out to ""
            repeat with theID in {\(rest.map(literal).joined(separator: ", "))}
                try
                    set n to note id (contents of theID)
                    if not (password protected of n) then set out to out & my describe(n)
                end try
            end repeat
            return out
            """) }
        var before: String?
        let all = rows.compactMap { row -> NoteBook.Remote? in
            guard let remote = remote(row) else { return nil }
            guard remote.isUnclear else { return remote }
            guard let old = try? open(remote.id, boxes) else { return remote }
            if before == nil { before = old }
            let parsed = NoteMarkup.parse(row[3])
            guard let lines = NotesBoxes.page(NoteMarkup.bare(parsed))?.lines else { return remote }
            return seen(remote, parsed, lines)
        }
        if let before { goBack(to: before) }
        return all
    }

    static func create(_ content: Note.Content, in folder: String, untitled: String, boxes: Boxes) throws -> NoteBook.Remote? {
        try write(content, untitled: untitled, boxes: boxes) { html in
            if let id = try NotesEvents.makeNote(in: folder, body: html) { return id }
            return try run("""
                if not (exists folder id \(literal(folder))) then return "missing"
                set n to make new note at folder id \(literal(folder)) with properties {body:\(literal(html))}
                return (id of n) & rs
                """).first?.first
        }
    }

    /// Nulo si la nota cambió en Notas desde `stamp`, si ya no está o si ahora no es momento: se resuelve en la siguiente vuelta.
    static func update(_ link: Note.Link, to content: Note.Content, untitled: String, boxes: Boxes) throws -> NoteBook.Remote? {
        func place(_ html: String) throws -> String? {
            guard try isUnchanged(link) else { return nil }
            try setBody(html, of: link.id)
            return link.id
        }
        guard link.isDrawn == false, boxes != .unavailable, NoteText.hasBoxes(link.there.text) else {
            return try write(content, on: link.id, untitled: untitled, boxes: boxes, place: place)
        }
        guard try isUnchanged(link), let before = try open(link.id, boxes) else { return nil }
        defer { goBack(to: before) }
        let old = NoteMarkup.lines(link.there, untitled: untitled), mine = NoteMarkup.lines(content, untitled: untitled)
        let page = NotesBoxes.page(old.map(\.text)), wanted = page.map { NotesBoxes.joined(mine, from: old, to: $0.lines) } ?? mine
        let new = wanted == mine ? content : NoteMarkup.content(wanted)
        func isBox(_ line: NotesBoxes.Line) -> Bool { line.kind != .text }
        var result: NoteBook.Remote?
        // Si solo se ha marcado o desmarcado algo, se pulsan esas casillas y el resto de la nota ni se toca.
        if let page, old.map(\.text) == wanted.map(\.text), old.map(isBox) == wanted.map(isBox) {
            result = page.apply(wanted) ? try described(link.id, page.lines) : try draw(new, on: link.id, untitled: untitled)
        } else {
            result = try write(new, on: link.id, untitled: untitled, boxes: boxes, place: place)
        }
        if wanted != mine { result?.joined = new }
        return result
    }

    private static func isUnchanged(_ link: Note.Link) throws -> Bool {
        if let now = stamp(link.id) { return now == link.stamp }
        return try run("""
            if not (exists note id \(literal(link.id))) then return ""
            if my stamp(modification date of note id \(literal(link.id))) is not \(literal(link.stamp)) then return ""
            return "yes" & rs
            """).isEmpty == false
    }
    private static func setBody(_ html: String, of id: String) throws {
        if NotesEvents.set("body", of: NotesEvents.note(id), to: .init(string: html)) { return }
        _ = try run("""
            set body of note id \(literal(id)) to \(literal(html))
            return ""
            """)
    }

    /// `place` guarda el HTML y da el identificador de la nota, o nulo si no era el momento.
    private static func write(_ content: Note.Content, on id: String? = nil, untitled: String, boxes: Boxes, place: (String) throws -> String?) throws -> NoteBook.Remote? {
        guard boxes != .unavailable, NoteText.hasBoxes(content.text) else {
            return try place(NoteMarkup.html(content, untitled: untitled)).flatMap(describe).flatMap(remote)
        }
        // Con la persona en otra nota de Notas, espera a que salga.
        if boxes == .locked { return nil }
        if boxes == .shown { guard let id, try selected() == id else { return nil } }
        let lines = NoteMarkup.lines(content, untitled: untitled)
        guard let id = try place(NoteMarkup.html(lines)) else { return nil }
        if let before = try? open(id, boxes) {
            defer { goBack(to: before) }
            if let page = NotesBoxes.page(lines.map(\.text)), page.apply(lines), let done = try? described(id, page.lines) { return done }
        }
        // No ha salido: dibujadas, que es mejor que perder cuáles estaban marcadas.
        return try draw(content, on: id, untitled: untitled)
    }

    private static func draw(_ content: Note.Content, on id: String, untitled: String) throws -> NoteBook.Remote? {
        try setBody(NoteMarkup.html(content, untitled: untitled), of: id)
        return try describe(id).flatMap(remote)
    }

    private static func describe(_ id: String) throws -> [String]? {
        try quickDescribe(id) ?? run("return my describe(note id \(literal(id)))").first
    }
    private static func described(_ id: String, _ lines: [NotesBoxes.Line]) throws -> NoteBook.Remote? {
        guard let row = try describe(id), let remote = remote(row) else { return nil }
        return seen(remote, NoteMarkup.parse(row[3]), lines)
    }
    private static func seen(_ remote: NoteBook.Remote, _ parsed: NoteMarkup.Parsed, _ lines: [NotesBoxes.Line]) -> NoteBook.Remote {
        let content = NoteMarkup.content(parsed, boxes: lines)
        return .init(id: remote.id, stamp: remote.stamp, content: content ?? remote.content, isReadOnly: content == nil)
    }

    /// Vacío si no hay ninguna.
    private static func selected() throws -> String {
        if let notes = NotesEvents.list("seln", of: .null()) { return notes.first.flatMap(NotesEvents.id) ?? "" }
        return try run("""
            try
                return (id of item 1 of (get selection)) & rs
            end try
            return ""
            """).first?.first ?? ""
    }
    private static func select(_ id: String) throws {
        if let note = NotesEvents.note(id) {
            let list = NSAppleEventDescriptor.list()
            list.insert(note, at: 1)
            if NotesEvents.set("seln", of: .null(), to: list) { return }
        }
        _ = try run("""
            set selection to {note id \(literal(id))}
            return ""
            """)
    }
    /// Abre la nota sin traer Notas delante y dice cuál había. Nulo si ahora no se puede.
    private static func open(_ id: String, _ boxes: Boxes) throws -> String? {
        guard boxes == .shown || boxes == .free else { return nil }
        let before = try selected()
        if before == id { return id }
        guard boxes == .free else { return nil }
        try select(id)
        return before
    }
    private static func goBack(to id: String) {
        guard !id.isEmpty, let now = try? selected(), now != id else { return }
        try? select(id)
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
        let hasExtras = fields.count > 4 && fields[4] == "yes"
        return .init(id: fields[0], stamp: fields[1], content: parsed.content, isReadOnly: parsed.isReadOnly || hasExtras,
                     isDrawn: NoteText.hasBoxes(parsed.content.text), isUnclear: !parsed.items.isEmpty && !hasExtras)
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
