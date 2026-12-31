import XCTest

@MainActor final class ShelfTests: XCTestCase {
    private var folder: URL!
    private let files = FileManager.default

    override func setUp() async throws {
        folder = files.temporaryDirectory.appending(path: "estante-\(UUID())").resolvingSymlinksInPath()
        for name in ["a", "b"] { try files.createDirectory(at: folder.appending(path: name), withIntermediateDirectories: true) }
    }
    override func tearDown() async throws { try? files.removeItem(at: folder) }

    private func make(_ path: String, _ text: String = "x") throws -> URL {
        let url = folder.appending(path: path)
        try Data(text.utf8).write(to: url)
        return url
    }
    private func store() -> ShelfStore {
        let store = ShelfStore(file: folder.appending(path: "estante.json"))
        store.load()
        return store
    }

    func testFollowsAFileThatMovesAndChangesName() async throws {
        let shelf = store(), old = try make("a/uno.txt"), new = folder.appending(path: "b/otro.txt")
        await shelf.add([old])
        try files.moveItem(at: old, to: new)
        await shelf.locate()
        XCTAssertEqual(shelf.items.map { $0.url.resolvingSymlinksInPath().path }, [new.path])
        XCTAssertEqual(shelf.items.map(\.state), [.here])
    }

    /// Muchas apps guardan escribiendo un archivo nuevo en el sitio del anterior.
    func testSurvivesAnAtomicSave() async throws {
        let shelf = store(), url = try make("a/uno.txt")
        await shelf.add([url])
        try Data("nuevo".utf8).write(to: url, options: .atomic)
        await shelf.locate()
        XCTAssertEqual(shelf.items.map(\.state), [.here])
        XCTAssertEqual(try String(contentsOf: XCTUnwrap(shelf.items.first).url, encoding: .utf8), "nuevo")
    }

    /// Otro archivo con el mismo nombre en el sitio de antes no debe confundirse con el movido.
    func testPrefersTheMovedFileOverANewOneInItsPlace() async throws {
        let shelf = store(), old = try make("a/uno.txt", "bueno"), new = folder.appending(path: "b/uno.txt")
        await shelf.add([old])
        try files.moveItem(at: old, to: new)
        _ = try make("a/uno.txt", "impostor")
        await shelf.locate()
        XCTAssertEqual(try String(contentsOf: XCTUnwrap(shelf.items.first).url, encoding: .utf8), "bueno")
    }

    func testRemovingCanBeUndone() async throws {
        let shelf = store()
        await shelf.add(try (1...5).map { try make("a/\($0).txt") })
        let before = shelf.items
        shelf.remove([before[1].id, before[3].id])
        XCTAssertEqual(shelf.items.count, 3)
        shelf.undo()
        XCTAssertEqual(shelf.items, before)
        XCTAssertEqual(store().items, before)
        shelf.remove(Set(before.map(\.id)))
        shelf.undo()
        XCTAssertEqual(shelf.items, before)
        // Paso a paso, hasta el principio.
        for item in before { shelf.remove([item.id]) }
        for left in 1...5 {
            shelf.undo()
            XCTAssertEqual(shelf.items.count, left)
        }
        XCTAssertEqual(shelf.items, before)
        XCTAssertTrue(shelf.removed.isEmpty)
        // Ni una más, y sin repetir lo que se haya vuelto a añadir entretanto.
        shelf.undo()
        shelf.remove([before[0].id])
        await shelf.add([before[0].url])
        shelf.undo()
        XCTAssertEqual(shelf.items.count, 5)
    }

    func testOneThatWasAlreadyThereGoesFirst() async throws {
        let shelf = store(), one = try make("a/uno.txt"), two = try make("a/dos.txt")
        await shelf.add([one])
        XCTAssertEqual(shelf.repeated, 0)
        await shelf.add([two])
        let id = shelf.items[1].id
        await shelf.add([one])
        XCTAssertEqual(shelf.items.map(\.name), ["uno.txt", "dos.txt"])
        XCTAssertEqual(shelf.items[0].id, id)
        XCTAssertEqual([shelf.repeated, shelf.arrivals], [1, 3])
    }

    func testSelectsLikeFinder() {
        let all = (0..<6).map { _ in UUID() }
        var chosen = ShelfSelection()
        func press(_ index: Int, command: Bool = false, shift: Bool = false) { chosen.press(all[index], in: all, command: command, shift: shift) }
        press(1)
        press(3)
        XCTAssertEqual(chosen.ids, [all[3]])
        press(5, command: true)
        press(3)
        XCTAssertEqual(chosen.ids, [all[3], all[5]], "Pulsar uno de los elegidos no suelta a los demás: se pueden ir a arrastrar")
        chosen.release(all[3])
        XCTAssertEqual(chosen.ids, [all[3]])
        press(1, shift: true)
        XCTAssertEqual(chosen.ids, Set(all[1...3]))
        press(2, command: true)
        XCTAssertEqual(chosen.ids, [all[1], all[3]])
        // El recuadro empieza de cero, o suma con ⌘ o ⇧; al encogerlo se suelta lo que deja de tocar.
        chosen.startSweep(adding: true)
        chosen.sweep([all[3], all[4]], command: true)
        XCTAssertEqual(chosen.ids, [all[1], all[4]])
        chosen.sweep([], command: true)
        XCTAssertEqual(chosen.ids, [all[1], all[3]])
        chosen.startSweep(adding: false)
        chosen.sweep([all[0]], command: false)
        XCTAssertEqual(chosen.ids, [all[0]])
    }

    /// Tres por fila: 0 1 2, 3 4 5, 6 7.
    func testArrowsMoveThroughTheGrid() {
        let all = (0..<8).map { _ in UUID() }
        var chosen = ShelfSelection()
        func go(_ step: Int, extends: Bool = false) -> [Int] {
            _ = chosen.step(step, in: all, columns: 3, extends: extends)
            return all.indices.filter { chosen.ids.contains(all[$0]) }
        }
        XCTAssertEqual(go(1), [0], "Sin nada elegido, la primera")
        XCTAssertEqual(go(-1), [0])
        XCTAssertEqual(go(-3), [0])
        XCTAssertEqual(go(1), [1])
        XCTAssertEqual(go(3), [4])
        XCTAssertEqual(go(1), [5])
        XCTAssertEqual(go(3), [7], "Debajo no hay: la última")
        XCTAssertEqual(go(3), [7])
        XCTAssertEqual(go(-3), [4])
        XCTAssertEqual(go(1, extends: true), [4, 5])
        XCTAssertEqual(go(-3, extends: true), [2, 3, 4])
        XCTAssertEqual(go(1), [3])
        chosen.clear()
        XCTAssertEqual(go(-1), [7], "Hacia atrás, por el final")
        XCTAssertNil(chosen.step(1, in: [], columns: 3, extends: false))
    }

    func testTheSweepTouchesTheRightOnes() {
        func touched(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> [Int] {
            ShelfSelection.touched(by: CGRect(x: x, y: y, width: width, height: height), count: 8, columns: 3, cell: CGSize(width: 90, height: 80), gap: 8)
        }
        XCTAssertEqual(touched(91, 0, 5, 300), [])
        XCTAssertEqual(touched(80, 70, 30, 30), [0, 1, 3, 4])
        XCTAssertEqual(touched(0, 0, 300, 10), [0, 1, 2])
        XCTAssertEqual(touched(0, 180, 400, 90), [6, 7])
    }

    func testSaysWhenAFileIsGone() async throws {
        let shelf = store(), url = try make("a/uno.txt")
        await shelf.add([url])
        try files.removeItem(at: url)
        await shelf.locate()
        XCTAssertEqual(shelf.items.map(\.state), [.missing])
        XCTAssertTrue(shelf.ready(shelf.items.map(\.id)).isEmpty)
    }

    func testRemovingNeverTouchesTheFile() async throws {
        let shelf = store(), one = try make("a/uno.txt"), two = try make("a/dos.txt")
        await shelf.add([one, two])
        shelf.remove(Set(shelf.items.map(\.id)))
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertTrue(files.fileExists(atPath: one.path) && files.fileExists(atPath: two.path))
    }

    func testDoesNotRepeatAndRemembersAfterRestart() async throws {
        let shelf = store(), one = try make("a/uno.txt"), two = folder.appending(path: "b")
        await shelf.add([one])
        await shelf.add([two, one])
        XCTAssertEqual(shelf.items.map { $0.url.lastPathComponent }, ["b", "uno.txt"])
        XCTAssertEqual(store().items, shelf.items)
        let mode = try files.attributesOfItem(atPath: folder.appending(path: "estante.json").path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }

    // MARK: Acercarse con archivos

    private let zone = DragApproach.zone(around: CGRect(x: 993, y: 300, width: 7, height: 200), isOnLeft: false)
    private func near(_ approach: inout DragApproach, _ places: [(Double, Double)], gesture: Int = 1, count: Int, files: Bool = true) -> [Bool] {
        places.map { x, y in
            approach.moved(to: CGPoint(x: x, y: y), in: zone, gesture: gesture, count: { count }, hasFiles: { files })
            return approach.isNear
        }
    }

    func testFilesAreNoticedBeforeTheyReachTheTab() {
        XCTAssertEqual(zone, CGRect(x: 920, y: 250, width: 80, height: 300))
        XCTAssertEqual(DragApproach.zone(around: CGRect(x: 0, y: 300, width: 7, height: 200), isOnLeft: true), CGRect(x: 0, y: 250, width: 80, height: 300))
        var approach = DragApproach(seen: 4)
        XCTAssertEqual(near(&approach, [(600, 400), (930, 400), (1000, 400), (900, 400), (950, 260), (950, 240)], count: 5), [false, true, true, false, true, false])
    }
    func testOtherDragsAreIgnored() {
        var approach = DragApproach(seen: 4)
        XCTAssertEqual(near(&approach, [(600, 400), (950, 400)], count: 5, files: false), [false, false], "texto o imágenes")
        approach.released { 5 }
        XCTAssertEqual(near(&approach, [(600, 400), (950, 400)], gesture: 2, count: 5), [false, false], "mover una ventana después de haber arrastrado archivos")
    }
    func testAFileDraggedFarAwayDoesNotCountLater() {
        var approach = DragApproach(seen: 4)
        XCTAssertEqual(near(&approach, [(300, 400), (500, 400)], count: 5), [false, false])
        approach.released { 5 }
        XCTAssertEqual(near(&approach, [(600, 400), (950, 400)], gesture: 2, count: 5), [false, false])
        approach.released { 5 }
        XCTAssertEqual(near(&approach, [(600, 400), (950, 400)], gesture: 3, count: 6), [false, true])
    }
    func testAnIconPickedUpInsideWaitsUntilItLeaves() {
        var approach = DragApproach(seen: 4)
        XCTAssertEqual(near(&approach, [(950, 400), (940, 420), (800, 400), (950, 400)], count: 5), [false, false, false, true])
    }
    func testThePasteboardIsReadOnlyOnTheWayIn() {
        var approach = DragApproach(seen: 4), reads = 0
        for x in stride(from: 500.0, through: 1000, by: 5) { approach.moved(to: CGPoint(x: x, y: 400), in: zone, gesture: 1, count: { reads += 1; return 5 }, hasFiles: { true }) }
        XCTAssertEqual(reads, 1)
        approach.released { reads += 1; return 5 }
        approach.released { reads += 1; return 5 }
        XCTAssertEqual(reads, 2, "un clic suelto no mira nada")
    }
}
