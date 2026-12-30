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

    func testMarkupSurvivesTheRoundTrip() {
        for text in ["", "uno", "uno\n\ntres", "☐ leche & pan\n☑ <b>\"hecho\"</b>", "a  b   c", "ñ 😀 é\n• punto", "\nempieza vacía", "acaba vacía\n"] {
            let content = Note.Content(title: "Título & más", text: text), back = NoteMarkup.parse(NoteMarkup.html(content, untitled: "Nota"))
            XCTAssertEqual(back.content, content, text)
            XCTAssertFalse(back.isReadOnly, text)
        }
        XCTAssertEqual(NoteMarkup.parse(NoteMarkup.html(.init(text: "x"), untitled: "Nota")).content, .init(title: "Nota", text: "x"))
    }

    /// Respuestas reales de Notas en macOS 27.
    func testReadsWhatNotesReturns() {
        let title = "<div><b><font face=\".AppleSystemUIFontBold\"><span style=\"font-size: 24px\">Ideas</span></font></b></div>\n"
        let plain = NoteMarkup.parse(title + "<div>tres &amp ñ 😀</div>\n<div><br></div>\n<div>☐ casilla</div>\n")
        XCTAssertEqual(plain.content, .init(title: "Ideas", text: "tres & ñ 😀\n\n☐ casilla"))
        XCTAssertFalse(plain.isReadOnly)
        let list = NoteMarkup.parse(title + "<ul>\n<li>uno</li>\n<li>dos<br></li>\n</ul>\n")
        XCTAssertEqual(list.content.text, "• uno\n• dos")
        XCTAssertTrue(list.isReadOnly)
        for rich in ["<div>a <b>b</b></div>", "<div><img src=\"x\"></div>", "<table><tr><td>1</td></tr></table>", "<div><a href=\"x\">y</a></div>"] {
            XCTAssertTrue(NoteMarkup.parse(title + rich).isReadOnly, rich)
        }
    }

    func testScriptTextCannotEscape() {
        XCTAssertEqual(NotesApp.literal("a\"b\\c\u{1E}\u{1F}"), "\"a\\\"b\\\\c\"")
    }

    // MARK: Casillas

    private typealias Line = NotesBoxes.Line

    func testBoxesInNotesAreReadAndWritten() {
        let content = Note.Content(title: "Súper", text: "cena\n☐ pan\n☑ leche & té\n☐ \n• punto\n\nfin")
        let lines = NoteMarkup.lines(content, untitled: "Nota")
        XCTAssertEqual(lines.map(\.kind), [.text, .text, .open, .done, .open, .text, .text, .text])
        XCTAssertEqual(NoteMarkup.html(lines), "<div><h1>Súper</h1></div><div>cena</div><div>pan</div><div>leche &amp; té</div><div><br></div><div>• punto</div><div><br></div><div>fin</div>")
        // Lo que devuelve Notas cuando ya son casillas: el HTML no dice cuáles están marcadas.
        let parsed = NoteMarkup.parse("<div><b><span>Súper</span></b></div><div>cena</div><ul>\n<li>pan</li>\n<li>leche &amp; té</li>\n<li><br></li>\n</ul>\n<div>• punto</div><div><br></div><div>fin</div>")
        XCTAssertTrue(parsed.isReadOnly)
        XCTAssertEqual(parsed.items, [1, 2, 3])
        XCTAssertEqual(NoteMarkup.bare(parsed), lines.map(\.text))
        XCTAssertEqual(NoteMarkup.content(parsed, boxes: lines), content)
    }

    func testOtherListsAreNotBoxes() {
        let list = NoteMarkup.parse("<div>A</div><ul><li>uno</li><li>dos</li></ul>")
        XCTAssertNil(NoteMarkup.content(list, boxes: [.init(text: "A", kind: .text), .init(text: "uno", kind: .other), .init(text: "dos", kind: .open)]))
        XCTAssertNil(NoteMarkup.content(list, boxes: [.init(text: "A", kind: .text)]))
        for rich in ["<ol><li>uno</li></ol>", "<ul class=\"Apple-dash-list\"><li>uno</li></ul>", "<ul><li>uno</li><ul><li>dentro</li></ul></ul>", "<ul><li><b>uno</b></li></ul>", "<ul><li>uno<br>dos</li></ul>"] {
            let parsed = NoteMarkup.parse("<div>A</div>" + rich)
            XCTAssertTrue(parsed.isReadOnly, rich)
            XCTAssertTrue(parsed.items.isEmpty, rich)
        }
        XCTAssertTrue(NoteMarkup.parse("<ul><li>título</li></ul><div>b</div>").items.isEmpty)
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
        func lines(_ text: String) -> [Line] { NoteMarkup.lines(.init(title: "A", text: text), untitled: "") }
        let old = lines("☐ uno\n☐ dos\n☑ tres")
        XCTAssertEqual(NotesBoxes.joined(lines("☑ uno\n☐ dos\nnuevo\n☑ tres"), from: old, to: lines("☐ uno\n☑ dos\n☐ tres\n")), lines("☑ uno\n☑ dos\nnuevo\n☐ tres"))
        XCTAssertEqual(NotesBoxes.joined(old, from: old, to: old), old)
        XCTAssertEqual(NoteMarkup.content(old), .init(title: "A", text: "☐ uno\n☐ dos\n☑ tres"))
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
