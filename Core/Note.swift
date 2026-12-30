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
        /// Sus casillas están en Notas dibujadas con un símbolo, no como casillas de verdad. Nulo: no se sabe.
        var isDrawn: Bool?
        /// Tiene una lista que aún no se ha podido mirar: puede ser de casillas.
        var isUnclear: Bool?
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
        var isDrawn = false, isUnclear = false
        /// Al enviarla, en Notas había casillas marcadas que aquí no: el resultado de unir las dos.
        var joined: Note.Content?
    }

    var pending: [Note] { notes.filter(\.isPending) }
    /// Ya están en Notas, pero con las casillas dibujadas.
    var drawn: [Note] { notes.filter { !$0.isReadOnly && !$0.isPending && $0.link.map { $0.isDrawn != false } == true && NoteText.hasBoxes($0.content.text) } }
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

    /// Las que hay que leer: nuevas o cambiadas desde la última vez. Con `seesBoxes`, también las que se quedaron sin mirar.
    func toRead(_ listing: [Listed], seesBoxes: Bool = false) -> [String] {
        let known = Dictionary(notes.compactMap(\.link).map { ($0.id, seesBoxes && $0.isUnclear == true ? "" : $0.stamp) }) { first, _ in first }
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
            let link = Note.Link(id: remote.id, stamp: remote.stamp, here: remote.content, there: remote.content, isDrawn: remote.isDrawn, isUnclear: remote.isUnclear)
            guard let index = notes.firstIndex(where: { $0.link?.id == remote.id }) else {
                notes.append(Note(content: remote.content, tint: nextTint, link: link, isReadOnly: remote.isReadOnly))
                continue
            }
            // No se sabe qué casillas están marcadas: se deja como estaba y se vuelve a mirar en la siguiente.
            if remote.isUnclear && !notes[index].isReadOnly { continue }
            let old = notes[index], cameBack = old.link!.there == remote.content && old.isReadOnly == remote.isReadOnly
            if cameBack {
                (notes[index].link!.stamp, notes[index].link!.isDrawn, notes[index].link!.isUnclear) = (remote.stamp, remote.isDrawn, remote.isUnclear)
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
        var sent = sent
        if let joined = remote.joined, notes[index].content == sent { (notes[index].content, sent) = (joined, joined) }
        notes[index].link = .init(id: remote.id, stamp: remote.stamp, here: sent, there: remote.content, isDrawn: remote.isDrawn)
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

/// Casillas y puntos escritos como texto. En Notas, las casillas pasan a ser de verdad si se puede: `NotesBoxes`.
enum NoteText {
    static let open = "☐ ", done = "☑ ", bullet = "• "
    private static let marks = [open, done, bullet]

    static func hasBoxes(_ text: String) -> Bool { text.split(separator: "\n").contains { [open, done].contains(mark(of: $0)) } }

    /// Se ha marcado o desmarcado algo, sin escribir.
    static func onlyMarksDiffer(_ a: String, _ b: String) -> Bool { a != b && a.replacing("☑", with: "☐") == b.replacing("☑", with: "☐") }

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
        html(([title(content, untitled)] + rows(content.text).map(String.init)))
    }
    /// Sin las marcas de las casillas: las pone Notas después.
    static func html(_ lines: [NotesBoxes.Line]) -> String { html(lines.map(\.text)) }

    private static func html(_ lines: [String]) -> String {
        "<div><h1>\(escaped(lines[0]))</h1></div>" + lines.dropFirst().map { $0.isEmpty ? "<div><br></div>" : "<div>\(escaped($0))</div>" }.joined()
    }
    private static func title(_ content: Note.Content, _ untitled: String) -> String { content.title.allSatisfy(\.isWhitespace) ? untitled : content.title }
    private static func rows(_ text: String) -> [Substring] { text.isEmpty ? [] : text.split(separator: "\n", omittingEmptySubsequences: false) }

    /// La nota línea a línea, con el título delante, como la enseña Notas.
    static func lines(_ content: Note.Content, untitled: String) -> [NotesBoxes.Line] {
        [.init(text: title(content, untitled), kind: .text)] + rows(content.text).map { row in
            switch NoteText.mark(of: row) {
            case NoteText.open: .init(text: String(row.dropFirst(NoteText.open.count)), kind: .open)
            case NoteText.done:
                // Notas no deja marcar una casilla sin texto.
                .init(text: String(row.dropFirst(NoteText.done.count)), kind: row.count == NoteText.done.count ? .open : .done)
            default: .init(text: String(row), kind: .text)
            }
        }
    }

    static func content(_ lines: [NotesBoxes.Line]) -> Note.Content {
        .init(title: lines[0].text, text: lines.dropFirst().map { ($0.kind == .done ? NoteText.done : $0.kind == .open ? NoteText.open : "") + $0.text }.joined(separator: "\n"))
    }

    /// Lo leído de Notas con cada casilla en su estado. Nulo si alguna línea de la lista no es una casilla.
    static func content(_ parsed: Parsed, boxes: [NotesBoxes.Line]) -> Note.Content? {
        var rows = rows(parsed.content.text).map(String.init)
        guard boxes.count > rows.count else { return nil }
        for index in rows.indices {
            let kind = boxes[index + 1].kind
            if parsed.items.contains(index) {
                guard kind == .open || kind == .done else { return nil }
                rows[index] = (kind == .done ? NoteText.done : NoteText.open) + rows[index].dropFirst(NoteText.bullet.count)
            } else if kind != .text { return nil }
        }
        return .init(title: parsed.content.title, text: rows.joined(separator: "\n"))
    }
    /// Lo mismo, sin los puntos que `parse` pone a las listas.
    static func bare(_ parsed: Parsed) -> [String] {
        [parsed.content.title] + rows(parsed.content.text).enumerated().map { String(parsed.items.contains($0) ? $1.dropFirst(NoteText.bullet.count) : $1) }
    }

    private static func escaped(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;").replacing("  ", with: "&nbsp; ")
    }

    struct Parsed {
        let content: Note.Content
        let isReadOnly: Bool
        /// Las líneas de `content.text` que son de una lista, si es lo único que impide escribirla: pueden ser casillas.
        var items: Set<Int> = []
    }

    /// La primera línea es el título, que puede llevar formato. En las demás, cualquier formato la hace de solo lectura:
    /// Brisa no sabe escribirlo y al enviarla se perdería. En las listas depende: el HTML no distingue una casilla de un punto.
    static func parse(_ html: String) -> Parsed {
        var lines: [String] = [], line = "", isOpen = false, isRich = false, items: Set<Int> = [], depth = 0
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
            case "ul":
                depth += closes ? -1 : 1
                // Con guiones, o una lista dentro de otra.
                if depth > 1 || !closes && tag != "ul" { isRich = true }
            case "li":
                if closes {
                    let count = lines.count
                    flush()
                    items.insert(count)
                    if lines.count != count + 1 || isTitle() || depth != 1 { isRich = true }
                } else { line += NoteText.bullet }
            default: isRich = true
            }
        }
        if isOpen { flush() }
        let title = lines.firstIndex { !$0.isEmpty }
        let body = title.map { Array(lines[($0 + 1)...]) } ?? []
        if let title, items.contains(title) { isRich = true }
        let own = isRich ? [] : Set(items.map { $0 - (title ?? 0) - 1 })
        return Parsed(content: .init(title: title.map { lines[$0] } ?? "", text: body.joined(separator: "\n")), isReadOnly: isRich || !items.isEmpty, items: own)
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
