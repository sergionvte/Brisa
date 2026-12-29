import Foundation

struct Note: Codable, Equatable, Identifiable, Sendable {
    enum Tint: String, Codable, CaseIterable, Sendable { case amber, blue, green, pink, violet }
    struct Content: Codable, Equatable, Sendable {
        var title = ""
        var text = ""
        var isBlank: Bool { (title + text).allSatisfy(\.isWhitespace) }
    }
    /// Lo que se sabe de su copia en la app Notas.
    struct Link: Codable, Equatable, Sendable {
        var id: String
        /// Fecha de cambio según Notas. Solo se compara consigo misma.
        var stamp: String
        /// Lo que había aquí y allí la última vez que coincidieron. Notas retoca lo que recibe, así que pueden diferir.
        var here: Content
        var there: Content
    }

    var id = UUID()
    var content = Content()
    var tint = Tint.amber
    var modified = Date.now
    var link: Link?
    /// Lleva formato de Notas que Brisa no sabe escribir: aquí solo se lee, para no estropearla.
    var isReadOnly = false

    /// Tiene algo que Notas todavía no.
    var isPending: Bool { !isReadOnly && !content.isBlank && content != link?.here }
}

/// Las notas de Brisa y las reglas para combinarlas con las de Notas. Ante la duda se queda con las dos versiones.
struct NoteBook: Codable, Equatable, Sendable {
    /// Las que se leen de la carpeta, de la más reciente a la más antigua.
    static let limit = 30
    static let tabs = 8

    private(set) var notes: [Note] = []
    /// Borradas aquí que faltan por borrar en Notas.
    private(set) var deleted: [String] = []

    struct Listed: Equatable, Sendable { let id, stamp: String }
    struct Remote: Equatable, Sendable {
        let id, stamp: String
        let content: Note.Content
        let isReadOnly: Bool
    }

    var pending: [Note] { notes.filter(\.isPending) }
    var hasWork: Bool { !deleted.isEmpty || !pending.isEmpty }

    /// Las que asoman por el borde: las más recientes, pero en el orden elegido, para que no bailen al escribir.
    var onEdge: [Note] {
        let recent = Set(notes.sorted { $0.modified > $1.modified }.prefix(Self.tabs).map(\.id))
        return notes.filter { recent.contains($0.id) }
    }
    var others: [Note] {
        let shown = Set(onEdge.map(\.id))
        return notes.filter { !shown.contains($0.id) }.sorted { $0.modified > $1.modified }
    }

    // MARK: Cambios hechos aquí

    subscript(id: Note.ID) -> Note? { notes.first { $0.id == id } }

    mutating func add() -> Note.ID {
        let note = Note(tint: nextTint)
        notes.append(note)
        return note.id
    }
    mutating func edit(_ id: Note.ID, _ content: Note.Content) {
        guard let index = notes.firstIndex(where: { $0.id == id }), !notes[index].isReadOnly, notes[index].content != content else { return }
        (notes[index].content, notes[index].modified) = (content, .now)
    }
    mutating func paint(_ id: Note.ID, _ tint: Note.Tint) {
        if let index = notes.firstIndex(where: { $0.id == id }) { notes[index].tint = tint }
    }
    /// La pone en ese sitio entre las que asoman; las que no asoman no se mueven.
    mutating func move(_ id: Note.ID, to row: Int) {
        var edge = onEdge
        guard let old = edge.firstIndex(where: { $0.id == id }), edge.indices.contains(row), row != old else { return }
        let slots = notes.indices.filter { index in edge.contains { $0.id == notes[index].id } }
        edge.insert(edge.remove(at: old), at: row)
        for (slot, note) in zip(slots, edge) { notes[slot] = note }
    }
    mutating func remove(_ id: Note.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        if let link = notes.remove(at: index).link { deleted.append(link.id) }
    }
    /// Las que se abrieron y se cerraron sin escribir nada.
    mutating func dropBlank(except open: Note.ID? = nil) { notes.removeAll { $0.link == nil && $0.content.isBlank && $0.id != open } }

    private var nextTint: Note.Tint {
        Note.Tint.allCases.min { a, b in notes.count { $0.tint == a } < notes.count { $0.tint == b } } ?? .amber
    }

    // MARK: Con Notas

    /// Las que hay que leer: nuevas o cambiadas desde la última vez.
    func toRead(_ listing: [Listed]) -> [String] {
        let known = Dictionary(notes.compactMap(\.link).map { ($0.id, $0.stamp) }) { first, _ in first }
        return recent(listing).filter { known[$0.id] != $0.stamp && !deleted.contains($0.id) }.map(\.id)
    }
    private func recent(_ listing: [Listed]) -> ArraySlice<Listed> { listing.sorted { $0.stamp > $1.stamp }.prefix(Self.limit) }

    /// `copyName` pone nombre a la copia que se guarda cuando la misma nota cambió en los dos sitios.
    mutating func merge(_ listing: [Listed], read: [Remote], copyName: (String) -> String) {
        let present = Set(listing.map(\.id)), kept = Set(recent(listing).map(\.id))
        notes = notes.compactMap { note in
            guard let link = note.link else { return note }
            if present.contains(link.id) { return kept.contains(link.id) || note.isPending ? note : nil }
            // Ya no está en la carpeta. Si aquí tenía algo nuevo, vuelve como nota nueva; si no, manda Notas.
            guard note.isPending else { return nil }
            var free = note
            free.link = nil
            return free
        }
        for remote in read.reversed() where !deleted.contains(remote.id) {
            let link = Note.Link(id: remote.id, stamp: remote.stamp, here: remote.content, there: remote.content)
            guard let index = notes.firstIndex(where: { $0.link?.id == remote.id }) else {
                notes.append(Note(content: remote.content, tint: nextTint, link: link, isReadOnly: remote.isReadOnly))
                continue
            }
            let old = notes[index], cameBack = old.link!.there == remote.content && old.isReadOnly == remote.isReadOnly
            if cameBack {
                notes[index].link!.stamp = remote.stamp
                continue
            }
            if old.isPending && old.content != remote.content {
                let copy = Note(content: .init(title: copyName(old.content.title), text: old.content.text), tint: old.tint)
                notes.insert(copy, at: index + 1)
            }
            (notes[index].content, notes[index].link, notes[index].isReadOnly, notes[index].modified) = (remote.content, link, remote.isReadOnly, .now)
        }
    }

    /// Notas ha guardado `sent`; entretanto se pudo seguir escribiendo.
    mutating func sent(_ id: Note.ID, _ sent: Note.Content, as remote: Remote) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else {
            // Se borró mientras se enviaba.
            if !deleted.contains(remote.id) { deleted.append(remote.id) }
            return
        }
        notes[index].link = .init(id: remote.id, stamp: remote.stamp, here: sent, there: remote.content)
    }
    mutating func deletedRemotely(_ id: String) { deleted.removeAll { $0 == id } }

    /// Al cambiar de carpeta: las que ya están en Notas se quedan allí, y aquí siguen las que tienen algo que no ha recibido.
    mutating func leaveFolder() {
        notes = notes.filter { $0.link == nil || $0.isPending }.map {
            var free = $0
            (free.link, free.isReadOnly) = (nil, false)
            return free
        }
        deleted = []
    }
}

/// Casillas y puntos escritos como texto, que es lo único que Notas conserva intacto.
enum NoteText {
    static let open = "☐ ", done = "☑ ", bullet = "• "
    private static let marks = [open, done, bullet]

    static func mark(of line: Substring) -> String? { marks.first { line.hasPrefix($0) } }

    /// Pone o quita la marca en cada línea; si alguna no la tiene, la pone en todas.
    static func toggled(_ mark: String, in lines: String) -> String {
        let all = lines.split(separator: "\n", omittingEmptySubsequences: false)
        func has(_ line: Substring) -> Bool { self.mark(of: line) == mark || mark == open && self.mark(of: line) == done }
        let removes = all.allSatisfy(has)
        return all.map { line in
            let bare = line.dropFirst(self.mark(of: line)?.count ?? 0)
            return removes ? String(bare) : has(line) ? String(line) : mark + bare
        }.joined(separator: "\n")
    }

    enum Return: Equatable { case plain, endList, next(String) }
    /// Qué hace Intro al final de una línea.
    static func onReturn(_ line: Substring) -> Return {
        guard let mark = mark(of: line) else { return .plain }
        return line.count == mark.count ? .endList : .next(mark == done ? open : mark)
    }
}

/// El HTML con el que Notas entrega y recibe una nota.
enum NoteMarkup {
    static func html(_ content: Note.Content, untitled: String) -> String {
        let title = content.title.allSatisfy(\.isWhitespace) ? untitled : content.title
        let lines = content.text.isEmpty ? [] : content.text.split(separator: "\n", omittingEmptySubsequences: false)
        return "<div><h1>\(escaped(title))</h1></div>" + lines.map { $0.isEmpty ? "<div><br></div>" : "<div>\(escaped(String($0)))</div>" }.joined()
    }

    private static func escaped(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;").replacing("  ", with: "&nbsp; ")
    }

    /// La primera línea es el título, que puede llevar formato. En las demás, cualquier formato la hace de solo lectura:
    /// Notas no distingue en su HTML una casilla de un punto, y al reescribirla se perdería.
    static func parse(_ html: String) -> (content: Note.Content, isReadOnly: Bool) {
        var lines: [String] = [], line = "", isOpen = false, isRich = false
        var rest = Substring(html)
        func isTitle() -> Bool { lines.allSatisfy(\.isEmpty) }
        func flush() {
            // Un salto al final de un bloque solo dice que el bloque existe.
            if line.hasSuffix("\n") { line.removeLast() }
            lines += line.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            (line, isOpen) = ("", false)
        }
        while let first = rest.first {
            guard first == "<", let end = rest.firstIndex(of: ">") else {
                let next = rest.dropFirst().firstIndex(of: "<") ?? rest.endIndex
                let text = decoded(rest[..<next].filter { !$0.isNewline })
                if !text.isEmpty { (line, isOpen) = (line + text, true) }
                rest = rest[next...]
                continue
            }
            let tag = rest[rest.index(after: rest.startIndex)..<end].lowercased(), closes = tag.hasPrefix("/")
            let name = String(tag.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber })
            rest = rest[rest.index(after: end)...]
            switch name {
            case "div":
                if isOpen { flush() }
                if !closes { isOpen = false }
            case "br": (line, isOpen) = (line + "\n", true)
            case "b", "font", "span", "h1", "h2", "h3":
                if !isTitle() { isRich = true }
            case "li":
                isRich = true
                if closes { flush() } else { line += NoteText.bullet }
            default: isRich = true
            }
        }
        if isOpen { flush() }
        let title = lines.firstIndex { !$0.isEmpty }
        let body = title.map { Array(lines[($0 + 1)...]) } ?? []
        return (.init(title: title.map { lines[$0] } ?? "", text: body.joined(separator: "\n")), isRich)
    }

    /// Notas se come a veces el punto y coma de «&amp;».
    private static func decoded(_ text: String) -> String {
        guard text.contains("&") else { return text.replacing("\u{A0}", with: " ") }
        return text.replacing(/&(?:(amp|lt|gt|quot|apos|nbsp)|#(\d+)|#x([0-9a-fA-F]+));?/) { match in
            switch match.output.1 {
            case "amp": return "&"
            case "lt": return "<"
            case "gt": return ">"
            case "quot": return "\""
            case "apos": return "'"
            case "nbsp": return " "
            default:
                let code = match.output.2.flatMap { UInt32($0) } ?? match.output.3.flatMap { UInt32($0, radix: 16) }
                return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(match.output.0)
            }
        }.replacing("\u{A0}", with: " ")
    }
}
