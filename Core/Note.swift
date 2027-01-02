import Foundation

struct Note: Codable, Equatable, Identifiable, Sendable {
    enum Tint: String, Codable, CaseIterable, Sendable { case amber, blue, green, pink, violet }
    struct Content: Codable, Equatable, Sendable {
        var title = ""
        var text = ""
        /// El formato de `text`. El título lleva siempre el suyo.
        var runs: [NoteRun] = []
        var isBlank: Bool { (title + text).allSatisfy(\.isWhitespace) }

        /// Solo `\n` separa líneas: con los de otros sistemas, las listas dejarían de verse. El formato se corre con el texto.
        var withPlainBreaks: Self {
            guard text.unicodeScalars.contains(where: NoteText.isOddBreak) else { return self }
            let old = Array(text.utf16)
            var new: [UInt16] = [], places: [Int] = []
            for (index, unit) in old.enumerated() {
                places.append(new.count)
                if unit == 10, index > 0, old[index - 1] == 13 { places[index] = new.count - 1 } else { new.append([13, 0x2028, 0x2029].contains(unit) ? 10 : unit) }
            }
            places.append(new.count)
            var result = self
            result.text = String(decoding: new, as: UTF16.self)
            result.runs = runs.filter { $0.start >= 0 && $0.end <= old.count }.map { NoteRun(start: places[$0.start], length: places[$0.end] - places[$0.start], style: $0.style) }.tidy
            return result
        }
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
        /// Nulo hasta que se mira la nota en Notas: el HTML no cuenta las citas ni lo resaltado.
        var freedom: NoteMarkup.Freedom?
        /// Leída por una versión de Brisa que entiende el formato.
        var hasFormat: Bool?
    }

    var id = UUID()
    var content = Content()
    var tint = Tint.amber
    /// Lo que la señala en vez del punto de color. El color sigue siendo el del cursor y las viñetas.
    var emoji: String?
    var modified = Date.now
    var link: Link?
    /// Lo que se le estaba dando a Notas para crearla. Si no contestó, pudo quedar allí: al verla se reconoce en vez de repetirla.
    var sending: Content?
    /// Lleva algo que Brisa no puede cambiar sin estropearlo: aquí solo se lee.
    var isReadOnly = false

    /// Tiene algo que Notas todavía no.
    var canFormat: Bool { !isReadOnly && link?.freedom != .textOnly }
    var isPending: Bool { !isReadOnly && !content.isBlank && content != link?.here }
}

extension Note {
    /// El título o, si no tiene, su primera línea.
    var heading: String {
        let title = content.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? content.text.split(separator: "\n", maxSplits: 1).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "" : title
    }
    /// El último emoji de lo escrito. Las cifras y signos que también pueden dibujarse así no cuentan si no lo están.
    static func emoji(in text: String) -> String? {
        text.last { $0.unicodeScalars.first?.properties.isEmoji == true && $0.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F } }.map(String.init)
    }
}

extension Note.Content {
    /// Las guardadas por versiones anteriores no llevan formato.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(title: try values.decode(String.self, forKey: .title), text: try values.decode(String.self, forKey: .text), runs: try values.decodeIfPresent([NoteRun].self, forKey: .runs) ?? [])
    }
}

extension NoteBook {
    /// Nota a nota: una que no se entiende no se lleva por delante a las demás.
    static func rescued(from data: Data) -> NoteBook? {
        guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let saved = all["notes"] as? [Any] else { return nil }
        var book = NoteBook()
        book.notes = saved.compactMap { one in
            guard var fields = one as? [String: Any] else { return nil }
            func read() -> Note? { (try? JSONSerialization.data(withJSONObject: fields)).flatMap { try? JSONDecoder().decode(Note.self, from: $0) } }
            if let note = read() { return note }
            // Lo único que puede ser nuevo sin afectar al texto.
            fields["tint"] = Note.Tint.amber.rawValue
            fields["emoji"] = nil
            return read()
        }
        book.deleted = all["deleted"] as? [String] ?? []
        return book
    }
    mutating func usePlainBreaks() { for index in notes.indices { notes[index].content = notes[index].content.withPlainBreaks } }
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
        /// Nulo si no se ha podido mirar en la propia Notas.
        var freedom: NoteMarkup.Freedom?
        /// Lo que hay que enseñar aquí después de enviarla, si no es lo que se envió: casillas marcadas allí, o formato que Notas no ha aceptado.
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
        if let index = notes.firstIndex(where: { $0.id == id }) { (notes[index].tint, notes[index].emoji) = (tint, nil) }
    }
    mutating func paint(_ id: Note.ID, emoji: String) {
        if let index = notes.firstIndex(where: { $0.id == id }) { notes[index].emoji = emoji }
    }

    /// Las que se llaman como otra de antes: la segunda lleva un 2. Es solo para distinguirlas; la nota no cambia.
    var numbers: [Note.ID: Int] {
        var seen: [String: Int] = [:], numbers: [Note.ID: Int] = [:]
        for note in notes {
            let count = seen[note.heading.lowercased(), default: 0] + 1
            seen[note.heading.lowercased()] = count
            if count > 1 { numbers[note.id] = count }
        }
        return numbers
    }
    func names(untitled: String) -> [Note.ID: String] {
        let numbers = numbers
        return Dictionary(uniqueKeysWithValues: notes.map { note in
            let name = note.heading.isEmpty ? untitled : note.heading
            return (note.id, numbers[note.id].map { "\(name) #\($0)" } ?? name)
        })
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
        // Las que una versión anterior no sabía leer.
        let unread = Set(notes.filter { $0.isReadOnly && $0.link?.hasFormat != true }.compactMap(\.link?.id))
        let known = Dictionary(notes.compactMap(\.link).map { ($0.id, seesBoxes && $0.isUnclear == true || unread.contains($0.id) ? "" : $0.stamp) }) { first, _ in first }
        return recent(listing).filter { known[$0.id] != $0.stamp && !deleted.contains($0.id) }.map(\.id)
    }
    private func recent(_ listing: [Listed]) -> ArraySlice<Listed> { listing.sorted { $0.stamp > $1.stamp }.prefix(Self.limit) }

    /// `copyName` pone nombre a la copia que se guarda cuando la misma nota cambió en los dos sitios.
    mutating func merge(_ listing: [Listed], read: [Remote], untitled: String = "", copyName: (String) -> String) {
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
            if adopt(remote, untitled: untitled) { continue }
            let link = Note.Link(id: remote.id, stamp: remote.stamp, here: remote.content, there: remote.content, isDrawn: remote.isDrawn, isUnclear: remote.isUnclear, freedom: remote.freedom, hasFormat: true)
            guard let index = notes.firstIndex(where: { $0.link?.id == remote.id }) else {
                notes.append(Note(content: remote.content, tint: nextTint, link: link, isReadOnly: remote.isReadOnly))
                continue
            }
            // No se sabe qué casillas están marcadas: se deja como estaba y se vuelve a mirar en la siguiente.
            if remote.isUnclear && !notes[index].isReadOnly { continue }
            let old = notes[index], cameBack = old.link!.there == remote.content && old.isReadOnly == remote.isReadOnly
            if cameBack {
                // Si no se ha podido mirar pero no ha cambiado, vale lo que se vio.
                let freedom = remote.freedom ?? (old.link!.stamp == remote.stamp ? old.link!.freedom : nil)
                (notes[index].link!.stamp, notes[index].link!.isDrawn, notes[index].link!.isUnclear) = (remote.stamp, remote.isDrawn, remote.isUnclear)
                (notes[index].link!.freedom, notes[index].link!.hasFormat) = (freedom, true)
                continue
            }
            if old.isPending && old.content != remote.content {
                let copy = Note(content: .init(title: copyName(old.content.title), text: old.content.text, runs: old.content.runs), tint: old.tint, emoji: old.emoji)
                notes.insert(copy, at: index + 1)
            }
            (notes[index].content, notes[index].link, notes[index].isReadOnly, notes[index].modified) = (remote.content, link, remote.isReadOnly, old.link!.stamp == remote.stamp ? old.modified : .now)
        }
    }

    /// Se apunta antes de pedir a Notas que la cree.
    mutating func willCreate(_ id: Note.ID, _ content: Note.Content) {
        if let index = notes.firstIndex(where: { $0.id == id }) { notes[index].sending = content }
    }
    /// Una que no se conocía puede ser la que se envió sin llegar a saber si Notas la guardó.
    private mutating func adopt(_ remote: Remote, untitled: String) -> Bool {
        guard !remote.isReadOnly || remote.isUnclear, !notes.contains(where: { $0.link?.id == remote.id }) else { return false }
        func lines(_ content: Note.Content) -> [String] {
            var lines = NoteRow.rows(content, untitled: untitled).map(\.trimmed.text)
            while lines.last?.isEmpty == true { lines.removeLast() }
            return lines
        }
        let theirs = lines(remote.content)
        guard let index = notes.firstIndex(where: { $0.link == nil && $0.sending.map(lines) == theirs }), let sent = notes[index].sending else { return false }
        // Si se quedó a medias y allí las listas no son las de aquí, se vuelve a enviar.
        let isWhole = remote.isUnclear || NoteRow.rows(sent, untitled: untitled).map(\.kind) == NoteRow.rows(remote.content, untitled: untitled).map(\.kind)
        notes[index].link = .init(id: remote.id, stamp: remote.stamp, here: isWhole ? sent : remote.content, there: remote.content, isDrawn: remote.isDrawn, isUnclear: remote.isUnclear, freedom: remote.freedom, hasFormat: true)
        notes[index].sending = nil
        return true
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
        notes[index].link = .init(id: remote.id, stamp: remote.stamp, here: sent, there: remote.content, isDrawn: remote.isDrawn, freedom: remote.freedom, hasFormat: true)
        notes[index].sending = nil
    }
    mutating func deletedRemotely(_ id: String) { deleted.removeAll { $0 == id } }

    /// Al cambiar de carpeta: las que ya están en Notas se quedan allí, y aquí siguen las que tienen algo que no ha recibido.
    mutating func leaveFolder() {
        notes = notes.filter { $0.link == nil || $0.isPending }.map {
            var free = $0
            (free.link, free.sending, free.isReadOnly) = (nil, nil, false)
            return free
        }
        deleted = []
    }
}
