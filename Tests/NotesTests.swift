import XCTest

final class NotesTests: XCTestCase {
    private typealias Remote = NoteBook.Remote
    private func remote(_ id: String, _ stamp: String, _ title: String, _ text: String = "", readOnly: Bool = false) -> Remote {
        .init(id: id, stamp: stamp, content: .init(title: title, text: text), isReadOnly: readOnly)
    }
    private func sync(_ book: inout NoteBook, _ all: [Remote]) {
        let listing = all.map { NoteBook.Listed(id: $0.id, stamp: $0.stamp) }, wanted = Set(book.toRead(listing))
        book.merge(listing, read: all.filter { wanted.contains($0.id) }) { $0 + " (copia)" }
    }

    // MARK: Formato

    private func rows(_ text: String, title: String = "A", _ runs: [NoteRun] = []) -> [NoteRow] { NoteRow.rows(.init(title: title, text: text, runs: runs), untitled: "Nota") }

    func testMarkupSurvivesTheRoundTrip() {
        for text in ["", "uno", "uno\n\ntres", "☐ leche & pan\n☑ <b>\"hecho\"</b>", "a  b   c", "ñ 😀 é", "\nempieza vacía", "acaba vacía\n", "• a\n• b\n\t• c\n\t\t• d\n• e\nfin", "⒈ uno\n\t⒈ dentro\n⒈ dos", "⁃ g\n• p"] {
            let content = Note.Content(title: "Título & más", text: text), back = NoteMarkup.parse(NoteMarkup.html(NoteRow.rows(content, untitled: "Nota"), drawsBoxes: true))
            XCTAssertEqual(back.content, content, text)
            XCTAssertEqual(back.freedom, .full, text)
        }
        XCTAssertEqual(NoteMarkup.parse(NoteMarkup.html(rows("x", title: ""), drawsBoxes: true)).content, .init(title: "Nota", text: "x"))
    }

    func testFormatSurvivesTheRoundTrip() {
        let styles: [NoteStyle] = [.init(marks: .bold), .init(marks: [.italic, .underline]), .init(marks: [.strike, .mono]), .init(size: .heading), .init(color: "#FF0000"), .init(link: "https://a.b/?c=1&d=2"), .init(marks: .bold, color: "#00FF00")]
        for style in styles {
            for text in ["hola 😀 mundo", "• hola 😀 mundo", "\t⒈ hola 😀 mundo"] {
                let start = (text as NSString).range(of: "😀").location
                let content = Note.Content(title: "T", text: text, runs: [.init(start: start, length: 2, style: style)])
                let back = NoteMarkup.parse(NoteMarkup.html(NoteRow.rows(content, untitled: ""), drawsBoxes: true))
                XCTAssertEqual(back.content, content)
                XCTAssertEqual(back.freedom, .full)
            }
        }
    }

    /// Respuestas reales de Notas en macOS 27.
    func testReadsWhatNotesReturns() {
        let title = "<div><b><font face=\".AppleSystemUIFontBold\"><span style=\"font-size: 24px\">Ideas</span></font></b></div>\n"
        let plain = NoteMarkup.parse(title + "<div>tres &amp ñ 😀</div>\n<div><br></div>\n<div>☐ casilla</div>\n")
        XCTAssertEqual(plain.content, .init(title: "Ideas", text: "tres & ñ 😀\n\n☐ casilla"))
        XCTAssertTrue(plain.isDrawn)
        let rich = NoteMarkup.parse(title + """
            <div>a <b>negrita</b> <b><i>ambas</i></b><br></div>
            <div><b><font face=".AppleSystemUIFontBold"><span style="font-size: 18px">Parte</span></font></b></div>
            <div><font face="Courier"><tt>mono</tt></font><font face=".AppleSystemUIFont"><span style="font-size: 13px"><tt><br></tt></span></font></div>
            <ul>
            <li>uno</li>
            <ul>
            <li>dentro</li>
            </ul>
            </ul>
            <ul class="Apple-dash-list">
            <li>guion</li>
            </ul>
            <ol>
            <li>n</li>
            </ol>
            <div><u><a href="https://e.com/a?b=1&c=2">enlace</a></u><br></div>
            """)
        XCTAssertEqual(rich.content.text, "a negrita ambas\nParte\nmono\n• uno\n\t• dentro\n⁃ guion\n⒈ n\nenlace")
        XCTAssertEqual(rich.content.runs.map(\.style), [.init(marks: .bold), .init(marks: [.bold, .italic]), .init(size: .heading), .init(marks: .mono), .init(link: "https://e.com/a?b=1&c=2")])
        XCTAssertEqual(rich.freedom, .full)
        XCTAssertFalse(rich.isDrawn)
        // Fotos y tablas: se sabe dónde están, y no se puede reescribir la nota entera.
        let extras = NoteMarkup.parse(title + "<div>a</div><div><img src=\"data:x\"><br></div><div><object><table><tr><td><div>1</div></td></tr></table></object><br></div><div>b</div>")
        XCTAssertEqual(extras.content.text, "a\n\u{FFFC}\n\u{FFFC}\nb")
        XCTAssertEqual(extras.content.runs.map(\.style.object), [.photo, .table])
        XCTAssertEqual(extras.freedom, .textOnly)
        for odd in ["<div style=\"text-align: center\">a</div>", "<div><font face=\"Papyrus\">a</font></div>", "<div><span style=\"font-size: 31px\">a</span></div>", "<div><video></video></div>", "<ul><li>uno<br>dos</li></ul>"] {
            XCTAssertEqual(NoteMarkup.parse(title + odd).freedom, .textOnly, odd)
        }
        XCTAssertEqual(NoteMarkup.parse("<div>sin estilo de título</div><div>b</div>").freedom, .title)
        XCTAssertEqual(NoteMarkup.withoutPictures(String(repeating: " ", count: 3000) + "a<img src=\"x\">b<img>c").trimmingCharacters(in: .whitespaces), "a<img>b<img>c")
    }

    func testPhotosInARowKeepTheirLines() {
        let parsed = NoteMarkup.parse("<div><h1>A</h1></div><div>a</div><div><img><img></div><div>b</div>"), object = "\u{FFFC}"
        let rows = NoteMarkup.rows(parsed, boxes: ["A", "a", object, object, "b"].map { .init(text: $0, kind: .text) })
        XCTAssertEqual(rows?.map(\.text), ["A", "a", object, object, "b"])
        XCTAssertEqual(rows?[3].runs, [.init(start: 0, length: 1, style: .init(object: .photo))])
        XCTAssertEqual(NoteMarkup.rows(parsed, boxes: ["A", "a", object + object, "b"].map { .init(text: $0, kind: .text) })?.count, 4)
    }

    /// Las guardadas antes de que hubiera formato.
    func testReadsOldNotes() throws {
        XCTAssertEqual(try JSONDecoder().decode(Note.Content.self, from: Data(#"{"title":"a","text":"b"}"#.utf8)), .init(title: "a", text: "b"))
        var book = NoteBook()
        sync(&book, [remote("a", "1", "A", "uno", readOnly: true), remote("b", "1", "B", "dos")])
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(book)) as? [String: Any])
        old["notes"] = (old["notes"] as! [[String: Any]]).map { note in
            var note = note, link = note["link"] as! [String: Any]
            link["hasFormat"] = nil
            note["link"] = link
            return note
        }
        var back = try JSONDecoder().decode(NoteBook.self, from: JSONSerialization.data(withJSONObject: old))
        let listing = [NoteBook.Listed(id: "a", stamp: "1"), .init(id: "b", stamp: "1")], date = back.notes.first { $0.isReadOnly }!.modified
        XCTAssertEqual(back.toRead(listing), ["a"])
        sync(&back, [remote("a", "1", "A", "• uno"), remote("b", "1", "B", "dos")])
        XCTAssertEqual(back.toRead(listing), [])
        let note = back.notes.first { $0.link?.id == "a" }!
        XCTAssertEqual(note.content.text, "• uno")
        XCTAssertFalse(note.isReadOnly)
        // Leerla mejor no la convierte en reciente.
        XCTAssertEqual(note.modified.timeIntervalSince(date), 0, accuracy: 0.001)
    }

    // MARK: Cambiar solo lo tocado

    private func applied(_ edits: [NotePatch.Edit], to old: [NoteRow]) -> String {
        let text = NSMutableString(string: old.map(\.text).joined(separator: "\n"))
        for edit in edits.reversed() { text.replaceCharacters(in: NSRange(location: edit.start, length: edit.length), with: edit.text) }
        return text as String
    }

    func testOnlyWhatChangesIsTouched() throws {
        let bold = NoteStyle(marks: .bold), runs = [NoteRun(start: 5, length: 5, style: bold)]
        let old = rows("hola mundo\nfin", runs)
        // Una letra más dentro de la negrita sigue en negrita.
        var patch = try XCTUnwrap(NotePatch(from: old, to: rows("hola mundos\nfin", [.init(start: 5, length: 6, style: bold)])))
        XCTAssertEqual(patch.edits, [.init(start: 12, length: 0, text: "s")])
        XCTAssertEqual(patch.result, rows("hola mundos\nfin", [.init(start: 5, length: 6, style: bold)]))
        // Partir una línea conserva el formato de las dos mitades.
        patch = try XCTUnwrap(NotePatch(from: old, to: rows("hola\nmundo\nfin", runs)))
        XCTAssertEqual(patch.result, rows("hola\nmundo\nfin", runs))
        XCTAssertEqual(patch.edits, [.init(start: 6, length: 1, text: "\n")])
        // Poner en negrita no cambia el texto: así se nota que hace falta otra vía.
        patch = try XCTUnwrap(NotePatch(from: rows("hola"), to: rows("hola", [.init(start: 0, length: 4, style: bold)])))
        XCTAssertTrue(patch.edits.isEmpty)
        XCTAssertEqual(patch.result, rows("hola"))
    }

    func testNewLinesJoinTheRightList() throws {
        for (old, new) in [("• a\nb", "• a\n• x\nb"), ("• a\nb", "• a\nx\nb"), ("a\n⒈ b", "a\n⒈ x\n⒈ b"), ("a\n⒈ b", "a\nx\n⒈ b"), ("• a", "• a\n• x"), ("• a\n• b\nc", "• b\nc"), ("a\n• b", "a"), ("a", "a\nb\nc")] {
            let patch = try XCTUnwrap(NotePatch(from: rows(old), to: rows(new)))
            XCTAssertEqual(patch.result, rows(new), new)
            XCTAssertEqual(applied(patch.edits, to: rows(old)), rows(new).map(\.text).joined(separator: "\n"))
        }
    }

    func testPhotosAreNeverRemoved() throws {
        let old = rows("antes\n\u{FFFC}\ndespués", [.init(start: 6, length: 1, style: .init(object: .photo))])
        XCTAssertNil(NotePatch(from: old, to: rows("antes\ndespués")))
        let new = rows("antes sí\n\u{FFFC}\nnueva\ndespués", [.init(start: 9, length: 1, style: .init(object: .photo))])
        XCTAssertEqual(try XCTUnwrap(NotePatch(from: old, to: new)).result, new)
    }

    func testAnyChangeGivesTheWantedText() throws {
        var random = SystemRandomNumberGenerator()
        let words = ["uno", "dos", "ñandú", "😀", "a  b", "", "tres cuatro", "1.5", "é", "e\u{301}", "👩\u{200D}💻", "👩💻", "<\u{301}", "\u{FFFC}"], marks = ["", "• ", "☐ ", "☑ ", "\t⒈ ", "⁃ "]
        func line() -> String { marks.randomElement(using: &random)! + (0..<Int.random(in: 0...3, using: &random)).map { _ in words.dropLast().randomElement(using: &random)! }.joined(separator: " ") }
        for _ in 0..<1500 {
            var lines = (0..<Int.random(in: 1...6, using: &random)).map { _ in line() }
            let old = rows(lines.joined(separator: "\n"))
            for _ in 0..<Int.random(in: 0...3, using: &random) {
                let place = Int.random(in: 0..<max(lines.count, 1), using: &random)
                switch Int.random(in: 0...2, using: &random) {
                case 0: lines.insert(line(), at: min(place, lines.count))
                case 1 where lines.count > 1: lines.remove(at: place)
                default: if lines.indices.contains(place) { lines[place] += " más" }
                }
            }
            let new = rows(lines.joined(separator: "\n"), title: Bool.random(using: &random) ? "A" : "Otro título"), patch = try XCTUnwrap(NotePatch(from: old, to: new))
            // Signo a signo: para `String`, «é» de una pieza y con la tilde aparte son lo mismo.
            XCTAssertEqual(Array(applied(patch.edits, to: old).utf16), Array(new.map(\.text).joined(separator: "\n").utf16))
            XCTAssertEqual(patch.result.map { Array($0.text.utf16) }, new.map { Array($0.text.utf16) })
        }
    }

    func testScriptTextCannotEscape() {
        XCTAssertEqual(NotesApp.literal("a\"b\\c\u{1E}\u{1F}"), "\"a\\\"b\\\\c\"")
        // Con una tilde o una unión detrás, la comilla y su añadido son una sola letra: se escapa igual.
        for joined in ["\u{301}", "\u{200D}", "\u{FE0F}"] {
            XCTAssertEqual(Array(NotesApp.literal("\"\(joined)\\\(joined)").utf16), Array("\"\\\"\(joined)\\\\\(joined)\"".utf16))
            let html = NoteMarkup.html(NoteRow.rows(.init(title: "A", text: "<\(joined)b&\(joined)"), untitled: "Nota"), drawsBoxes: true)
            XCTAssertTrue((html as NSString).range(of: "&lt;", options: .literal).length > 0, html)
            XCTAssertEqual((html as NSString).range(of: "<\(joined)", options: .literal).length, 0, html)
        }
    }

    // MARK: Casillas

    private typealias Line = NotesBoxes.Line

    func testBoxesInNotesAreReadAndWritten() {
        let content = Note.Content(title: "Súper", text: "cena\n☐ pan\n☑ leche & té\n☐ \n\nfin"), rows = NoteRow.rows(content, untitled: "Nota"), lines = rows.map(\.line)
        XCTAssertEqual(lines.map(\.kind), [.text, .text, .open, .done, .open, .text, .text])
        XCTAssertEqual(NoteMarkup.html(rows, drawsBoxes: false), "<div><h1>Súper</h1></div><div>cena</div><div>pan</div><div>leche &amp; té</div><div><br></div><div><br></div><div>fin</div>")
        // Lo que devuelve Notas cuando ya son casillas: el HTML no dice cuáles están marcadas.
        let parsed = NoteMarkup.parse("<div><h1>Súper</h1></div><div>cena</div><ul>\n<li>pan</li>\n<li>leche &amp; té</li>\n<li><br></li>\n</ul>\n<div><br></div><div>fin</div>")
        XCTAssertTrue(parsed.hasLists)
        XCTAssertEqual(parsed.rows.map(\.text), lines.map(\.text))
        XCTAssertEqual(NoteMarkup.rows(parsed, boxes: lines).map(NoteRow.content), content)
    }

    func testFindsBoxesWhereverTheyAre() {
        for text in ["☐ a", "a\n☑ b", "\n\n\t\t☐ a", "• a\r\nb\n☐ "] { XCTAssertTrue(NoteText.hasBoxes(text), text) }
        for text in ["", "\n", "a ☐ b", "• a\n⒈ b", "☁️ nube", "☐sin espacio"] { XCTAssertFalse(NoteText.hasBoxes(text), text) }
    }

    func testOtherListsAreNotBoxes() {
        let list = NoteMarkup.parse("<div>A</div><ul><li>uno</li><li>dos</li></ul>")
        XCTAssertEqual(NoteMarkup.rows(list, boxes: [.init(text: "A", kind: .text), .init(text: "uno", kind: .number), .init(text: "dos", kind: .open)]).map(NoteRow.content)?.text, "⒈ uno\n☐ dos")
        XCTAssertNil(NoteMarkup.rows(list, boxes: [.init(text: "A", kind: .text)]))
        XCTAssertNil(NoteMarkup.rows(list, boxes: [.init(text: "A", kind: .text), .init(text: "uno", kind: .text), .init(text: "dos", kind: .open)]))
    }

    func testABoxNobodyCouldSeeChangesNothing() {
        var book = NoteBook()
        sync(&book, [remote("a", "1", "A", "☑ uno")])
        var unclear = remote("a", "2", "A", "• uno", readOnly: true)
        unclear.isUnclear = true
        sync(&book, [unclear])
        XCTAssertEqual(book.notes[0].content.text, "☑ uno")
        XCTAssertFalse(book.notes[0].isReadOnly)
        // Sigue pendiente de leer hasta que se pueda.
        XCTAssertEqual(book.toRead([.init(id: "a", stamp: "2")]), ["a"])
        sync(&book, [remote("a", "2", "A", "☐ uno")])
        XCTAssertEqual(book.notes[0].content.text, "☐ uno")
        // Una nueva se ve, solo para leer, y se vuelve a mirar cuando haya permiso.
        var new = remote("b", "1", "B", "• dos", readOnly: true)
        new.isUnclear = true
        sync(&book, [remote("a", "2", "A", "☐ uno"), new])
        let listing = [NoteBook.Listed(id: "a", stamp: "2"), .init(id: "b", stamp: "1")]
        XCTAssertEqual(book.notes.first { $0.link?.id == "b" }?.isReadOnly, true)
        XCTAssertEqual(book.toRead(listing), [])
        XCTAssertEqual(book.toRead(listing, seesBoxes: true), ["b"])
    }

    func testMarksFromBothSidesAreJoined() {
        func lines(_ text: String) -> [Line] { rows(text).map(\.line) }
        let old = lines("☐ uno\n☐ dos\n☑ tres")
        XCTAssertEqual(NotesBoxes.joined(lines("☑ uno\n☐ dos\nnuevo\n☑ tres"), from: old, to: lines("☐ uno\n☑ dos\n☐ tres\n")), lines("☑ uno\n☑ dos\nnuevo\n☐ tres"))
        XCTAssertEqual(NotesBoxes.joined(old, from: old, to: old), old)
        XCTAssertEqual(lines("☑ ")[1].kind, .open)

        var book = NoteBook()
        let id = book.add(), sent = Note.Content(title: "A", text: "☑ uno\n☐ dos"), both = Note.Content(title: "A", text: "☑ uno\n☑ dos")
        book.edit(id, sent)
        var reply = remote("a", "1", "A", both.text)
        reply.joined = both
        book.sent(id, sent, as: reply)
        XCTAssertEqual(book[id]?.content, both)
        XCTAssertFalse(book.hasWork)
    }

    func testDrawnBoxesAreFoundOnce() {
        var book = NoteBook()
        var old = remote("a", "1", "A", "☐ uno")
        old.isDrawn = true
        sync(&book, [old, remote("b", "1", "B", "☐ de verdad"), remote("c", "1", "C", "texto")])
        XCTAssertEqual(book.drawn.map(\.content.title), ["A"])
        XCTAssertFalse(book.hasWork)
        let note = book.drawn[0]
        book.sent(note.id, note.content, as: remote("a", "2", "A", "☐ uno"))
        XCTAssertTrue(book.drawn.isEmpty)
    }

    func testMarks() {
        XCTAssertEqual(NoteText.toggled(NoteText.open, in: "a\n• b\n☑ c"), "☐ a\n☐ b\n☑ c")
        XCTAssertEqual(NoteText.toggled(NoteText.open, in: "☐ a\n☑ c"), "a\nc")
        XCTAssertEqual(NoteText.toggled(NoteText.bullet, in: "☐ a"), "• a")
        XCTAssertEqual(NoteText.onReturn("☑ a"), .next("☐ "))
        XCTAssertTrue(NoteText.onlyMarksDiffer("☐ a\n☑ b", "☑ a\n☑ b"))
        XCTAssertFalse(NoteText.onlyMarksDiffer("☐ a", "☐ ab"))
        XCTAssertFalse(NoteText.onlyMarksDiffer("☐ a", "☐ a"))
        XCTAssertEqual(NoteText.onReturn("• "), .endList)
        XCTAssertEqual(NoteText.onReturn("\t⒈ a"), .next("\t⒈ "))
        XCTAssertEqual(NoteText.toggled(NoteText.number, in: "\t• a\nb"), "\t⒈ a\n⒈ b")
        XCTAssertEqual(NoteText.onReturn("hola"), .plain)
    }

    // MARK: Combinar con Notas

    func testTakesChangesFromEachSide() {
        var book = NoteBook()
        sync(&book, [remote("a", "1", "Ideas", "uno")])
        XCTAssertEqual(book.notes.map(\.content.text), ["uno"])
        XCTAssertFalse(book.hasWork)
        // Cambia en el iPhone.
        sync(&book, [remote("a", "2", "Ideas", "dos")])
        XCTAssertEqual(book.notes.map(\.content.text), ["dos"])
        // Cambia aquí.
        let id = book.notes[0].id
        book.edit(id, .init(title: "Ideas", text: "tres"))
        XCTAssertEqual(book.pending.map(\.id), [id])
        book.sent(id, .init(title: "Ideas", text: "tres"), as: remote("a", "3", "Ideas", "tres"))
        XCTAssertFalse(book.hasWork)
        sync(&book, [remote("a", "3", "Ideas", "tres")])
        XCTAssertEqual(book.notes.count, 1)
    }

    func testConflictKeepsBoth() {
        var book = NoteBook()
        sync(&book, [remote("a", "1", "Ideas", "uno")])
        book.edit(book.notes[0].id, .init(title: "Ideas", text: "aquí"))
        sync(&book, [remote("a", "2", "Ideas", "allí")])
        XCTAssertEqual(book.notes.map(\.content), [.init(title: "Ideas", text: "allí"), .init(title: "Ideas (copia)", text: "aquí")])
        XCTAssertEqual(book.pending.map(\.content.text), ["aquí"])
    }

    func testTextNotesRetouchesDoesNotLoop() {
        var book = NoteBook()
        let id = book.add()
        book.edit(id, .init(text: "sin título "))
        book.sent(id, .init(text: "sin título "), as: remote("a", "1", "Nota", "sin título"))
        XCTAssertFalse(book.hasWork)
        sync(&book, [remote("a", "2", "Nota", "sin título")])
        XCTAssertEqual(book[id]?.content.text, "sin título ")
        XCTAssertFalse(book.hasWork)
    }

    func testWritingWhileSendingStaysPending() {
        var book = NoteBook()
        let id = book.add()
        book.edit(id, .init(title: "a"))
        book.edit(id, .init(title: "ab"))
        book.sent(id, .init(title: "a"), as: remote("x", "1", "a"))
        XCTAssertEqual(book.pending.map(\.content.title), ["ab"])
    }

    /// Notas crea la nota y no contesta: al verla allí se reconoce, por muchas veces que se intente.
    func testANoteCreatedWithoutAnAnswerIsNotRepeated() {
        var book = NoteBook()
        let id = book.add(), text = Note.Content(title: "Compra", text: "pan\nleche")
        book.edit(id, text)
        book.willCreate(id, text)
        for stamp in ["1", "2", "3"] { sync(&book, [remote("a", stamp, "Compra", "pan\nleche")]) }
        XCTAssertEqual(book.notes.map(\.id), [id])
        XCTAssertEqual(book.notes[0].link?.id, "a")
        XCTAssertFalse(book.hasWork)
    }
    func testWhatWasWrittenAfterwardsIsStillPending() {
        var book = NoteBook()
        let id = book.add()
        book.edit(id, .init(title: "Compra"))
        book.willCreate(id, .init(title: "Compra"))
        book.edit(id, .init(title: "Compra", text: "pan"))
        sync(&book, [remote("a", "1", "Compra")])
        XCTAssertEqual(book.notes.count, 1)
        XCTAssertEqual(book.pending.map(\.content.text), ["pan"])
        XCTAssertEqual(book.notes[0].link?.id, "a")
    }
    /// Sin haberla enviado, una igual es otra nota: no se juntan.
    func testTwoEqualNotesAreNotJoined() {
        var book = NoteBook()
        book.edit(book.add(), .init(title: "Compra"))
        sync(&book, [remote("a", "1", "Compra")])
        XCTAssertEqual(book.notes.count, 2)
    }

    func testOddLineBreaksBecomePlainAndKeepTheFormat() {
        let bold = NoteStyle(marks: .bold)
        let odd = Note.Content(title: "a", text: "uno\r\ndos\u{2028}tres", runs: [.init(start: 5, length: 3, style: bold), .init(start: 9, length: 4, style: bold)])
        let plain = odd.withPlainBreaks, text = plain.text as NSString
        XCTAssertEqual(Array(plain.text.utf16), Array("uno\ndos\ntres".utf16))
        XCTAssertEqual(plain.runs.map { text.substring(with: NSRange(location: $0.start, length: $0.length)) }, ["dos", "tres"])
        XCTAssertEqual(plain.withPlainBreaks, plain)
    }

    // MARK: En el disco

    private func place() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "notas-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path); try? FileManager.default.removeItem(at: folder) }
        return folder.appending(path: "notas.json")
    }
    private func names(beside file: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path).sorted() }

    func testNotesWithTheSameTitleAreNumbered() {
        var book = NoteBook()
        let ids = ["Compra", "compra ", "Viaje", "Compra", "", ""].map { title in let id = book.add(); book.edit(id, .init(title: title)); return id }
        book.edit(ids[4], .init(text: "Viaje\nsalida"))
        let names = book.names(untitled: "Nueva")
        XCTAssertEqual(ids.map { names[$0] }, ["Compra", "compra #2", "Viaje", "Compra #3", "Viaje #2", "Nueva"])
        XCTAssertEqual(book[ids[1]]?.content.title, "compra ")
        book.remove(ids[0])
        XCTAssertEqual(book.numbers, [ids[3]: 2, ids[4]: 2])
    }

    func testAnEmojiReplacesTheColorUntilAnotherIsChosen() throws {
        XCTAssertEqual(["🛒", "a🛒", "👩🏽‍🚀", "🇲🇽", "❤️", "1️⃣", "🛒🎁"].map { Note.emoji(in: $0) }, ["🛒", "🛒", "👩🏽‍🚀", "🇲🇽", "❤️", "1️⃣", "🎁"])
        for text in ["", "a", "1", "#", "©", "ñ"] { XCTAssertNil(Note.emoji(in: text), text) }
        var book = NoteBook()
        let id = book.add()
        book.paint(id, .green)
        book.paint(id, emoji: "🛒")
        // Se guarda, y las notas de antes, que no lo llevan, se siguen leyendo.
        let saved = try JSONEncoder().encode(book), read = try JSONDecoder().decode(NoteBook.self, from: saved)
        XCTAssertEqual(read[id]?.emoji, "🛒")
        XCTAssertEqual(read[id]?.tint, .green)
        // El orden de los campos cambia cada vez: la coma puede ir delante o detrás.
        let without = String(decoding: saved, as: UTF8.self).replacing(/"emoji":"🛒",|,"emoji":"🛒"/, with: "")
        XCTAssertFalse(without.contains("emoji"))
        let old = try JSONDecoder().decode(NoteBook.self, from: Data(without.utf8))
        XCTAssertNil(old[id]?.emoji)
        book.paint(id, .blue)
        XCTAssertNil(book[id]?.emoji)
    }

    /// Una nota que no se entiende no se lleva a las demás, y el archivo de antes sigue entero.
    @MainActor func testOneDamagedNoteDoesNotLoseTheRest() throws {
        let file = try place()
        var book = NoteBook()
        for title in ["uno", "dos", "tres"] { book.edit(book.add(), .init(title: title)) }
        var all = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(book)) as? [String: Any]), notes = try XCTUnwrap(all["notes"] as? [[String: Any]])
        notes[0]["tint"] = "un color de otra versión"
        notes[1]["content"] = 5
        all["notes"] = notes
        let damaged = try JSONSerialization.data(withJSONObject: all)
        try damaged.write(to: file)
        let store = NotesStore(file: file)
        store.load()
        XCTAssertEqual(store.book.notes.map(\.content.title), ["uno", "tres"])
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(store.damaged)), damaged)
        // Lo rescatado ya está guardado, y la siguiente vez no se avisa.
        let next = NotesStore(file: file)
        next.load()
        XCTAssertEqual(next.book.notes.map(\.content.title), ["uno", "tres"])
        XCTAssertNil(next.damaged)
        XCTAssertEqual(try names(beside: file).count, 2)
    }

    @MainActor func testAFailedSaveIsToldAndTriedAgain() throws {
        let file = try place(), folder = file.deletingLastPathComponent().path, store = NotesStore(file: file)
        store.load()
        let id = store.add()
        store.edit(id) { $0.title = "importante" }
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        store.save()
        XCTAssertTrue(store.isUnsaved)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
        store.save()
        XCTAssertFalse(store.isUnsaved)
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("importante"))
        store.stop()
    }

    /// No se puede leer ni apartar: antes se quedan sin guardar las nuevas que pisar las de siempre.
    func testAnUnreadableFileIsNeverOverwritten() throws {
        let file = try place(), folder = file.deletingLastPathComponent().path
        try Data("mis notas".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        let saved = SavedFile(file)
        XCTAssertNil(saved.read(NoteBook.self))
        XCTAssertThrowsError(try saved.write(NoteBook()))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
        try saved.write(NoteBook())
        let copy = try XCTUnwrap(saved.copy)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "mis notas")
        XCTAssertEqual(try names(beside: file).count, 2)
    }

    func testRemovals() {
        var book = NoteBook()
        sync(&book, [remote("a", "1", "A"), remote("b", "1", "B"), remote("c", "1", "C")])
        let a = book.notes.first { $0.content.title == "A" }!.id, b = book.notes.first { $0.content.title == "B" }!.id
        book.edit(a, .init(title: "A", text: "nuevo"))
        book.remove(b)
        XCTAssertEqual(book.deleted, ["b"])
        // En Notas ya no están ni A ni C; B sigue hasta que se borre.
        sync(&book, [remote("b", "1", "B")])
        XCTAssertEqual(book.notes.map(\.content.title), ["A"])
        XCTAssertNil(book.notes[0].link)
        book.deletedRemotely("b")
        XCTAssertTrue(book.deleted.isEmpty)
        // Borrada mientras se enviaba.
        book.remove(a)
        book.sent(a, .init(title: "A"), as: remote("z", "9", "A"))
        XCTAssertEqual(book.deleted, ["z"])
    }

    func testReadOnlyNotesAreNeverSent() {
        var book = NoteBook()
        sync(&book, [remote("a", "1", "A", "• uno", readOnly: true)])
        book.edit(book.notes[0].id, .init(title: "A", text: "otro"))
        XCTAssertEqual(book.notes[0].content.text, "• uno")
        XCTAssertFalse(book.hasWork)
    }

    /// Notas no aceptó un formato: aquí se ve lo que hay allí, salvo que se haya seguido escribiendo.
    func testShowsWhatNotesKept() {
        var book = NoteBook()
        let id = book.add(), sent = Note.Content(title: "A", text: "uno", runs: [.init(start: 0, length: 3, style: .init(marks: .bold))]), kept = Note.Content(title: "A", text: "uno")
        var reply = remote("a", "1", "A", "uno")
        reply.joined = kept
        book.edit(id, sent)
        XCTAssertTrue(book.hasWork)
        book.sent(id, sent, as: reply)
        XCTAssertEqual(book[id]?.content, kept)
        XCTAssertFalse(book.hasWork)
    }

    func testOnlyTheMostRecentAreRead() {
        var book = NoteBook()
        let all = (100..<150).map { remote("n\($0)", "\($0)", "Nota \($0)") }
        sync(&book, all)
        XCTAssertEqual(book.notes.count, NoteBook.limit)
        XCTAssertTrue(book.notes.contains { $0.content.title == "Nota 149" })
        XCTAssertEqual(book.onEdge.count, NoteBook.tabs)
        XCTAssertEqual(book.onEdge.count + book.others.count, book.notes.count)
        XCTAssertTrue(book.toRead(all.map { .init(id: $0.id, stamp: $0.stamp) }).isEmpty)
    }

    func testMovingANoteKeepsItsPlaceAfterWritingAndSyncing() throws {
        var book = NoteBook()
        let ids = ["A", "B", "C"].map { title in
            let id = book.add()
            book.edit(id, .init(title: title))
            return id
        }
        book.move(ids[2], to: 0)
        XCTAssertEqual(book.onEdge.map(\.content.title), ["C", "A", "B"])
        book.edit(ids[1], .init(title: "B2"))
        XCTAssertEqual(book.onEdge.map(\.content.title), ["C", "A", "B2"])
        // Lo de Notas llega detrás, y el orden se guarda.
        book.move(ids[2], to: 2)
        sync(&book, [remote("x", "1", "X")])
        XCTAssertEqual(book.onEdge.map(\.content.title), ["A", "B2", "C", "X"])
        XCTAssertEqual(try JSONDecoder().decode(NoteBook.self, from: JSONEncoder().encode(book)).notes.map(\.id), book.notes.map(\.id))
        // Fuera de sitio o desconocida: nada.
        let before = book
        book.move(ids[0], to: 9)
        book.move(UUID(), to: 0)
        XCTAssertEqual(book, before)
    }

    func testMovingLeavesTheNotesUnderMoreWhereTheyWere() {
        var book = NoteBook()
        sync(&book, (100..<112).map { remote("n\($0)", "\($0)", "\($0)") })
        let edge = book.onEdge.map(\.id), others = book.others.map(\.id)
        book.move(edge[7], to: 1)
        XCTAssertEqual(book.onEdge.map(\.id), [edge[0], edge[7]] + edge[1...6])
        XCTAssertEqual(book.others.map(\.id), others)
    }

    func testChangingFolderLosesNothing() {
        var book = NoteBook()
        sync(&book, [remote("a", "1", "A"), remote("b", "1", "B")])
        book.edit(book.notes.first { $0.content.title == "A" }!.id, .init(title: "A", text: "sin enviar"))
        book.leaveFolder()
        XCTAssertEqual(book.notes.map(\.content.title), ["A"])
        XCTAssertEqual(book.pending.count, 1)
        XCTAssertNil(book.notes[0].link)
    }
}
