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
}
