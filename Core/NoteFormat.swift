import Foundation

/// El formato de un trozo de texto, con lo que Notas entrega y recibe.
struct NoteStyle: Codable, Hashable, Sendable {
    struct Marks: OptionSet, Codable, Hashable, Sendable {
        let rawValue: Int
        static let bold = Marks(rawValue: 1), italic = Marks(rawValue: 2), underline = Marks(rawValue: 4), strike = Marks(rawValue: 8), mono = Marks(rawValue: 16)
    }
    enum Size: String, Codable, Sendable { case title, heading }
    /// Lo que no es texto: se ve que está, y se queda como está.
    enum Object: String, Codable, Sendable { case photo, table }

    var marks: Marks = []
    var size: Size?
    var color: String?
    var link: String?
    var object: Object?
    static let plain = NoteStyle()
}

/// Dónde se aplica, en unidades UTF-16.
struct NoteRun: Codable, Hashable, Sendable {
    var start, length: Int
    var style: NoteStyle
    var end: Int { start + length }
}

extension [NoteRun] {
    /// Sin huecos vacíos ni trozos seguidos con el mismo formato.
    var tidy: [NoteRun] {
        filter { $0.length > 0 && $0.style != .plain }.sorted { $0.start < $1.start }.reduce(into: []) { all, run in
            if let last = all.last, last.end == run.start, last.style == run.style { all[all.count - 1].length += run.length } else { all.append(run) }
        }
    }
    func within(_ start: Int, _ end: Int) -> [NoteRun] {
        compactMap { run in
            let from = Swift.max(run.start, start), to = Swift.min(run.end, end)
            return from < to ? NoteRun(start: from - start, length: to - from, style: run.style) : nil
        }.tidy
    }
    func moved(by offset: Int) -> [NoteRun] { map { .init(start: $0.start + offset, length: $0.length, style: $0.style) } }
}

/// Las listas escritas como texto: un tabulador por nivel, un símbolo y un espacio. El editor dibuja encima lo que toca.
enum NoteText {
    static let open = "☐ ", done = "☑ ", bullet = "• ", dash = "⁃ ", number = "⒈ "
    static let marks = [open, done, bullet, dash, number]
    static func isOddBreak(_ letter: Unicode.Scalar) -> Bool { ["\r", "\u{2028}", "\u{2029}"].contains(letter) }
    /// Lo que ocupa una foto o una tabla.
    static let object: Character = "\u{FFFC}"

    struct Lead: Equatable {
        var level: Int
        var mark: String
        var text: String { String(repeating: "\t", count: level) + mark }
        /// En unidades UTF-16; todos los símbolos ocupan una.
        var length: Int { level + 2 }
    }
    static func lead(of line: Substring) -> Lead? {
        let level = line.prefix { $0 == "\t" }.count
        return mark(of: line.dropFirst(level)).map { Lead(level: level, mark: $0) }
    }
    static func mark(of line: Substring) -> String? { marks.first { line.hasPrefix($0) } }
    static func isBox(_ mark: String?) -> Bool { mark == open || mark == done }

    static func hasLists(_ text: String) -> Bool { text.split(separator: "\n").contains { lead(of: $0) != nil } }
    /// Se pregunta a cada letra: busca el símbolo, que es rápido, y solo repasa líneas hasta la primera.
    static func hasBoxes(_ text: String) -> Bool {
        var text = text
        // «☐» y «☑» empiezan igual.
        guard text.withUTF8({ memmem($0.baseAddress, $0.count, [0xE2, 0x98] as [UInt8], 2) != nil }) else { return false }
        var rest = text[...]
        while !rest.isEmpty {
            let end = rest.utf8.firstIndex(of: 10)
            if isBox(lead(of: rest[..<(end ?? rest.endIndex)])?.mark) { return true }
            guard let end else { break }
            rest = rest[rest.utf8.index(after: end)...]
        }
        return false
    }
    /// Se ha marcado o desmarcado algo, sin escribir.
    static func onlyMarksDiffer(_ a: String, _ b: String) -> Bool { a != b && a.replacing("☑", with: "☐") == b.replacing("☑", with: "☐") }

    /// Cómo empieza cada línea al poner o quitar la marca; si alguna no la tiene, la pone en todas.
    static func leads(toggling mark: String, in lines: [Substring]) -> [String] {
        let old = lines.map(lead)
        func has(_ lead: Lead?) -> Bool { lead?.mark == mark || mark == open && lead?.mark == done }
        let removes = old.allSatisfy(has)
        return old.map { lead in removes ? "" : has(lead) ? lead!.text : Lead(level: lead?.level ?? 0, mark: mark).text }
    }
    static func toggled(_ mark: String, in lines: String) -> String {
        let all = lines.split(separator: "\n", omittingEmptySubsequences: false)
        return zip(leads(toggling: mark, in: all), all).map { $0 + $1.dropFirst(lead(of: $1)?.text.count ?? 0) }.joined(separator: "\n")
    }

    enum Return: Equatable { case plain, endList, next(String) }
    /// Qué hace Intro al final de una línea.
    static func onReturn(_ line: Substring) -> Return {
        guard var lead = lead(of: line) else { return .plain }
        if line.count == lead.text.count { return .endList }
        if lead.mark == done { lead.mark = open }
        return .next(lead.text)
    }
}

/// Una línea de la nota, sin el símbolo de su lista.
struct NoteRow: Equatable, Sendable {
    var list: String?
    var level = 0
    var text = ""
    var runs: [NoteRun] = []

    var isBox: Bool { NoteText.isBox(list) }
    private static let kinds: [String: NotesBoxes.Kind] = [NoteText.open: .open, NoteText.done: .done, NoteText.bullet: .bullet, NoteText.dash: .dash, NoteText.number: .number]
    var kind: NotesBoxes.Kind { list.flatMap { Self.kinds[$0] } ?? .text }
    static func list(_ kind: NotesBoxes.Kind) -> String? { kinds.first { $1 == kind }?.key }
    var line: NotesBoxes.Line { .init(text: text, kind: kind) }

    /// La nota entera, con el título delante, como la enseña Notas.
    static func rows(_ content: Note.Content, untitled: String) -> [NoteRow] {
        var rows = [NoteRow(text: content.title.allSatisfy(\.isWhitespace) ? untitled : content.title)], start = 0
        guard !content.text.isEmpty else { return rows }
        for line in content.text.split(separator: "\n", omittingEmptySubsequences: false) {
            let lead = NoteText.lead(of: line), end = start + line.utf16.count, text = String(line.dropFirst(lead?.text.count ?? 0))
            // Notas no deja marcar una casilla sin texto.
            let list = lead?.mark == NoteText.done && text.isEmpty ? NoteText.open : lead?.mark
            rows.append(.init(list: list, level: lead?.level ?? 0, text: text, runs: content.runs.within(start + (lead?.length ?? 0), end)))
            start = end + 1
        }
        return rows
    }
    static func content(_ rows: [NoteRow]) -> Note.Content {
        var text = "", runs: [NoteRun] = [], start = 0
        for (index, row) in rows.dropFirst().enumerated() {
            let line = (index > 0 ? "\n" : "") + (row.list.map { NoteText.Lead(level: row.level, mark: $0).text } ?? "")
            start += line.utf16.count
            runs += row.runs.moved(by: start)
            text += line + row.text
            start += row.text.utf16.count
        }
        return .init(title: rows.first?.text ?? "", text: text, runs: runs.tidy)
    }
    /// Sin espacios al final: Notas los quita a veces.
    var trimmed: NoteRow {
        var row = self
        while row.text.last?.isWhitespace == true { row.text.removeLast() }
        row.runs = row.runs.within(0, row.text.utf16.count)
        return row
    }
}

/// Los cambios mínimos para que el texto que hay en Notas pase a ser el de aquí, y cómo quedaría su formato: lo nuevo toma el de al lado.
struct NotePatch {
    struct Edit: Equatable { var start, length: Int; var text: String }
    private(set) var edits: [Edit] = []
    private(set) var result: [NoteRow] = []

    /// Nulo si se llevaría por delante una foto o una tabla.
    init?(from old: [NoteRow], to new: [NoteRow]) {
        var starts = [0]
        for row in old { starts.append(starts.last! + row.text.utf16.count + 1) }
        func end(_ index: Int) -> Int { starts[index + 1] - 1 }
        func joined(_ rows: ArraySlice<NoteRow>) -> String { rows.map(\.text).joined(separator: "\n") }
        func matches(_ a: NoteRow, _ b: NoteRow) -> Bool { a.level == b.level && (a.list == b.list || a.isBox && b.isBox) }

        var i = 0, j = 0
        for (nextI, nextJ) in Self.common(old.map { Array($0.text.utf16) }, new.map { Array($0.text.utf16) }) + [(old.count, new.count)] {
            let gone = old[i..<nextI], came = new[j..<nextJ]
            if gone.isEmpty, let first = came.first {
                // En el lado de la lista a la que pertenece.
                if i > 0, i == old.count || matches(old[i - 1], first) || !matches(old[i], first) { edits.append(.init(start: end(i - 1), length: 0, text: "\n" + joined(came))) } else {
                    edits.append(.init(start: starts[i], length: 0, text: joined(came) + "\n"))
                }
            } else if came.isEmpty, !gone.isEmpty {
                let isLast = nextI == old.count && i > 0, from = isLast ? end(i - 1) : starts[i], to = isLast || nextI == old.count ? end(nextI - 1) : starts[nextI]
                edits.append(.init(start: from, length: to - from, text: ""))
            } else if !gone.isEmpty { edits += Self.words(joined(gone), joined(came)).map { .init(start: $0.start + starts[i], length: $0.length, text: $0.text) } }
            (i, j) = (nextI + 1, nextJ + 1)
        }

        // Lo que hará el editor de Notas: cada letra nueva toma el formato de la anterior, o el de la primera que sustituye.
        struct Mark { var style = NoteStyle.plain; var list: String?; var level = 0 }
        var text = Array(joined(old[...]).utf16), marks: [Mark] = []
        for (index, row) in old.enumerated() {
            var line = Array(repeating: Mark(list: row.list, level: row.level), count: row.text.utf16.count + (index < old.count - 1 ? 1 : 0))
            for run in row.runs { for place in run.start..<min(run.end, line.count) { line[place].style = run.style } }
            marks += line
        }
        var last = Mark(list: old.last?.list, level: old.last?.level ?? 0)
        let object = String(NoteText.object).utf16.first!, newline = UInt16(10)
        for edit in edits.reversed() {
            let range = edit.start..<edit.start + edit.length
            guard !text[range].contains(object) else { return nil }
            let isLineStart = edit.start == 0 || text[edit.start - 1] == newline
            var near = edit.length > 0 || isLineStart ? edit.start < marks.count ? marks[edit.start] : last : marks[edit.start - 1]
            (near.style.object, near.style.link) = (nil, nil)
            if edit.length == 0, edit.start == marks.count, !isLineStart { last = near }
            text.replaceSubrange(range, with: Array(edit.text.utf16))
            marks.replaceSubrange(range, with: Array(repeating: near, count: edit.text.utf16.count))
        }
        var start = 0
        for line in text.split(separator: newline, omittingEmptySubsequences: false) {
            let first = start < marks.count ? marks[start] : last
            let runs = (0..<line.count).map { NoteRun(start: $0, length: 1, style: marks[start + $0].style) }.tidy
            result.append(.init(list: first.list, level: first.level, text: String(decoding: line, as: UTF16.self), runs: runs))
            start += line.count + 1
        }
    }

    /// Las parejas que no cambian, en orden. Se comparan letra a letra: para `String`, dos formas de escribir «é» son iguales.
    private static func common(_ old: [[UInt16]], _ new: [[UInt16]]) -> [(Int, Int)] {
        let change = new.difference(from: old), removed = Set(change.removals.map(Self.offset)), added = Set(change.insertions.map(Self.offset))
        return Array(zip(old.indices.filter { !removed.contains($0) }, new.indices.filter { !added.contains($0) }))
    }
    private static func offset(_ change: CollectionDifference<[UInt16]>.Change) -> Int {
        switch change { case .insert(let offset, _, _), .remove(let offset, _, _): offset }
    }
    /// Palabra a palabra, para no tocar el formato de las que no cambian.
    private static func words(_ old: String, _ new: String) -> [Edit] {
        func split(_ text: String) -> [String] {
            text.reduce(into: []) { words, letter in
                if letter.isLetter || letter.isNumber, let last = words.last?.last, last.isLetter || last.isNumber { words[words.count - 1].append(letter) } else { words.append(String(letter)) }
            }
        }
        let a = split(old), b = split(new)
        var edits: [Edit] = [], i = 0, j = 0, start = 0
        for (nextI, nextJ) in common(a.map { Array($0.utf16) }, b.map { Array($0.utf16) }) + [(a.count, b.count)] {
            let gone = a[i..<nextI].joined(), came = b[j..<nextJ].joined()
            if !gone.utf16.elementsEqual(came.utf16) {
                // Dentro de la palabra, solo lo que cambia.
                func same(_ pair: (Character, Character)) -> Bool { pair.0.utf16.elementsEqual(pair.1.utf16) }
                let head = zip(gone, came).prefix(while: same).count, rest = (gone.dropFirst(head), came.dropFirst(head))
                let tail = zip(rest.0.reversed(), rest.1.reversed()).prefix(while: same).count
                edits.append(.init(start: start + gone.prefix(head).utf16.count, length: rest.0.dropLast(tail).utf16.count, text: String(rest.1.dropLast(tail))))
            }
            start += gone.utf16.count + (nextI < a.count ? a[nextI].utf16.count : 0)
            (i, j) = (nextI + 1, nextJ + 1)
        }
        return edits
    }
}

/// El HTML con el que Notas entrega y recibe una nota.
enum NoteMarkup {
    /// Con `drawsBoxes`, las casillas van con su símbolo; si no, como líneas normales que Notas convierte después.
    static func html(_ rows: [NoteRow], drawsBoxes: Bool) -> String {
        var html = "<div><h1>\(escaped(rows[0].text))</h1></div>", stack: [String] = []
        func tag(_ list: String) -> String { list == NoteText.number ? "ol" : "ul" }
        func close(to level: Int) { while stack.count > level { html += "</\(tag(stack.removeLast()))>" } }
        for row in rows.dropFirst() {
            guard let list = row.list, !row.isBox else {
                close(to: 0)
                let mark = row.isBox && drawsBoxes ? NoteText.Lead(level: row.level, mark: row.list!).text : ""
                let inside = mark + styled(row)
                html += "<div>\(inside.isEmpty ? "<br>" : inside)</div>"
                continue
            }
            close(to: row.level + 1)
            if stack.last != list, stack.count == row.level + 1 { close(to: row.level) }
            while stack.count <= row.level {
                stack.append(list)
                html += list == NoteText.dash ? "<ul class=\"Apple-dash-list\">" : "<\(tag(list))>"
            }
            html += "<li>\(row.text.isEmpty ? "<br>" : styled(row))</li>"
        }
        close(to: 0)
        return html
    }
    private static func styled(_ row: NoteRow) -> String {
        let text = Array(row.text.utf16)
        var html = "", place = 0
        func add(_ end: Int, _ style: NoteStyle) {
            guard end > place else { return }
            // Una foto no se puede enviar.
            var piece = escaped(String(decoding: text[place..<end], as: UTF16.self).filter { $0 != NoteText.object })
            place = end
            guard !piece.isEmpty else { return }
            for (mark, tag) in [(NoteStyle.Marks.mono, "tt"), (.strike, "strike"), (.underline, "u"), (.italic, "i"), (.bold, "b")] where style.marks.contains(mark) { piece = "<\(tag)>\(piece)</\(tag)>" }
            if let size = style.size { piece = "<b><span style=\"font-size: \(size == .title ? 24 : 18)px\">\(piece)</span></b>" }
            if let color = style.color { piece = "<font color=\"\(escaped(color))\">\(piece)</font>" }
            if let link = style.link { piece = "<a href=\"\(escaped(link))\">\(piece)</a>" }
            html += piece
        }
        for run in row.runs {
            add(run.start, .plain)
            add(min(run.end, text.count), run.style)
        }
        add(text.count, .plain)
        return html
    }
    private static func escaped(_ text: String) -> String {
        // Signo a signo: con una tilde suelta detrás, «<» y su tilde son una sola letra y no se encontraría.
        text.replacingScalars { ["&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;"][$0] }.replacing("  ", with: "&nbsp; ")
    }

    /// Lo que se puede hacer con el formato de una nota sin estropearla.
    enum Freedom: Int, Codable, Comparable, Sendable {
        /// Se puede reescribir entera.
        case full
        /// El título lleva un estilo que al reescribirla cambiaría: solo si hace falta.
        case title
        /// Tiene algo que Brisa no sabe escribir: solo se cambia el texto, en su sitio.
        case textOnly
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    struct Parsed {
        /// El título va primero.
        var rows: [NoteRow]
        var freedom: Freedom
        /// Hay símbolos de lista escritos como texto normal.
        var isDrawn: Bool
        var content: Note.Content { NoteRow.content(rows) }
        /// El HTML no distingue una casilla de un punto, y junta en una sola las listas distintas que van seguidas.
        var hasLists: Bool { rows.contains { $0.list != nil } }
        var hasObjects: Bool { rows.contains { $0.text.contains(NoteText.object) } }
    }

    /// Lo leído de Notas con cada lista como es de verdad. Nulo si no cuadra.
    static func rows(_ parsed: Parsed, boxes: [NotesBoxes.Line]) -> [NoteRow]? {
        guard var rows = apart(parsed.rows, as: boxes.map(\.text)), boxes.count >= rows.count else { return nil }
        for index in rows.indices {
            guard (rows[index].list == nil) == (boxes[index].kind == .text) else { return nil }
            rows[index].list = NoteRow.list(boxes[index].kind)
        }
        return rows
    }

    /// Las fotos seguidas, cada una en la línea en la que está.
    private static func apart(_ rows: [NoteRow], as lines: [String]) -> [NoteRow]? {
        var result: [NoteRow] = []
        for row in rows {
            var row = row
            while result.count < lines.count, row.text.contains(NoteText.object), row.trimmed.text != lines[result.count] {
                let line = lines[result.count], length = line.utf16.count
                guard line.contains(NoteText.object), row.text.hasPrefix(line) else { return nil }
                result.append(.init(list: row.list, level: row.level, text: line, runs: row.runs.within(0, length)))
                (row.text, row.runs) = (String(row.text.dropFirst(line.count)), row.runs.within(length, row.text.utf16.count))
            }
            result.append(row)
        }
        return result
    }

    static func parse(_ html: String) -> Parsed {
        var rows: [NoteRow] = [], text = "", runs: [NoteRun] = [], isOpen = false, isOdd = false
        var lists: [String] = [], styles: [(tag: String, style: NoteStyle)] = [], rest = Substring(html)
        func add(_ piece: String, _ style: NoteStyle) {
            runs.append(.init(start: text.utf16.count, length: piece.utf16.count, style: style))
            (text, isOpen) = (text + piece, true)
        }
        func flush(_ list: String? = nil) {
            // Un salto al final de un bloque solo dice que el bloque existe.
            if text.hasSuffix("\n") { text.removeLast() }
            var start = 0
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                let end = start + line.utf16.count
                rows.append(.init(list: list, level: list == nil ? 0 : lists.count - 1, text: String(line), runs: runs.within(start, end)))
                start = end + 1
            }
            (text, runs, isOpen) = ("", [], false)
        }
        while let first = rest.first {
            guard first == "<", let end = rest.firstIndex(of: ">") else {
                let next = rest.dropFirst().firstIndex(of: "<") ?? rest.endIndex, piece = decoded(rest[..<next].filter { !$0.isNewline })
                if !piece.isEmpty { add(piece, styles.last?.style ?? .plain) }
                rest = rest[next...]
                continue
            }
            let whole = String(rest[rest.index(after: rest.startIndex)..<end]), tag = whole.lowercased(), closes = tag.hasPrefix("/")
            let name = String(tag.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber })
            rest = rest[rest.index(after: end)...]
            func value(_ key: String) -> String? {
                whole.range(of: " " + key + "=\"", options: .caseInsensitive).map { decoded(String(whole[$0.upperBound...].prefix { $0 != "\"" })) }
            }
            var style = styles.last?.style ?? .plain
            switch name {
            case "div":
                if isOpen { flush() }
                if !closes && tag != "div" { isOdd = true }
                continue
            case "br":
                add("\n", .plain)
                continue
            case "ul", "ol":
                if isOpen { flush(lists.last) }
                if closes { _ = lists.popLast() } else { lists.append(name == "ol" ? NoteText.number : tag.contains("dash") ? NoteText.dash : NoteText.bullet) }
                continue
            case "li":
                guard closes, let list = lists.last else { continue }
                let count = rows.count
                flush(list)
                if rows.count != count + 1 { isOdd = true }
                continue
            case "img":
                add(String(NoteText.object), .init(object: .photo))
                isOdd = true
                continue
            case "object":
                guard !closes else { continue }
                rest = rest.range(of: "</object>").map { rest[$0.upperBound...] } ?? ""
                add(String(NoteText.object), .init(object: .table))
                isOdd = true
                continue
            case "b", "strong", "h3": style.marks.insert(.bold)
            case "i", "em": style.marks.insert(.italic)
            case "u": style.marks.insert(.underline)
            case "strike", "s": style.marks.insert(.strike)
            case "tt": style.marks.insert(.mono)
            case "h1": style.size = .title
            case "h2": style.size = .heading
            case "a": style.link = value("href")
            case "font":
                if let color = value("color") { style.color = color.uppercased() }
                if let face = value("face"), !face.hasPrefix(".AppleSystemUIFont"), face != "Courier" { isOdd = true }
            case "span":
                if !closes, let css = value("style") {
                    switch css.replacing(" ", with: "").replacing(";", with: "") {
                    case "font-size:24px": style.size = .title
                    case "font-size:18px": style.size = .heading
                    case "font-size:13px", "font-size:12px": break
                    default: isOdd = true
                    }
                }
            default:
                isOdd = true
                continue
            }
            if !closes { styles.append((name, style)) } else if let index = styles.lastIndex(where: { $0.tag == name }) { styles.remove(at: index) }
        }
        if isOpen { flush() }
        for index in rows.indices {
            rows[index].runs = rows[index].runs.map { run in
                var run = run
                // Los títulos ya van en negrita y los enlaces, subrayados.
                if run.style.size != nil { run.style.marks.remove(.bold) }
                if run.style.link != nil { run.style.marks.remove(.underline) }
                return run
            }.tidy
        }
        rows.removeFirst(rows.firstIndex { !$0.text.isEmpty } ?? rows.count)
        if rows.isEmpty { rows = [.init()] }
        let title = rows[0], isUsual = title.text.isEmpty || title.runs == [.init(start: 0, length: title.text.utf16.count, style: .init(size: .title))]
        if title.list != nil || title.text.contains(NoteText.object) { isOdd = true }
        rows[0] = .init(text: title.text)
        return Parsed(rows: rows, freedom: isOdd ? .textOnly : isUsual ? .full : .title, isDrawn: rows.contains { $0.list == nil && NoteText.lead(of: Substring($0.text)) != nil })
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

    /// Las fotos vienen dentro del HTML y pesan mucho: solo hace falta saber dónde están.
    static func withoutPictures(_ html: String) -> String {
        guard html.utf8.count > 2_000, html.contains("<img") else { return html }
        let parts = html.components(separatedBy: "<img")
        return parts[0] + parts.dropFirst().map { part in "<img" + (part.firstIndex(of: ">").map { String(part[$0...]) } ?? ">") }.joined()
    }
}

extension String {
    /// Nulo deja el signo como está.
    func replacingScalars(_ change: (Unicode.Scalar) -> String?) -> String {
        var result = String.UnicodeScalarView()
        for letter in unicodeScalars { if let new = change(letter) { result.append(contentsOf: new.unicodeScalars) } else { result.append(letter) } }
        return String(result)
    }
}
