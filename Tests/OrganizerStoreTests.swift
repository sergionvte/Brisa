import XCTest

@MainActor final class OrganizerStoreTests: XCTestCase {
    private var home: URL!
    private var store: OrganizerStore!
    private let fm = FileManager.default

    override func setUp() async throws {
        home = fm.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString)")
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        store = OrganizerStore(organizer: Organizer(home: home, historyURL: home.appending(path: "historial.json")))
    }
    override func tearDown() async throws { try fm.removeItem(at: home) }

    @discardableResult private func write(_ path: String, _ text: String = "x") throws -> URL {
        let url = home.appending(path: path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }
    private func text(_ path: String) -> String? { try? String(contentsOf: home.appending(path: path), encoding: .utf8) }
    private func exists(_ path: String) -> Bool { fm.fileExists(atPath: home.appending(path: path).path) }
    private func folder(_ name: String) -> KnownFolder { KnownFolder(name: name, url: home.appending(path: name)) }
    private func moves(_ name: String) async throws -> [OrganizerMove] {
        try await store.plan(home.appending(path: name), mode: .files).get().moves
    }

    func testPreparingMovesNothing() async throws {
        try write("D/a.pdf")
        try write("D/b.zip")
        await store.prepare(folder("D"))
        guard case .review(let planned) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(planned.map(\.move.group), ["Documentos", "Comprimidos"])
        XCTAssertTrue(planned.allSatisfy { $0.problem == nil })
        XCTAssertTrue(exists("D/a.pdf") && exists("D/b.zip") && !exists("D/Documentos"))
        XCTAssertFalse(exists("historial.json"))
    }

    func testOnlyWhatWasShownIsMoved() async throws {
        try write("D/a.pdf")
        try write("D/Documentos/a.pdf", "viejo")
        await store.prepare(folder("D"))
        guard case .review(let planned) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(planned.filter(\.move.isRenamed).map(\.move.to.lastPathComponent), ["a 2.pdf"])
        try write("D/tarde.pdf")
        await store.confirm()
        guard case .done(let applied) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(applied.moved, 1)
        XCTAssertEqual(applied.failures, [])
        XCTAssertEqual(text("D/Documentos/a.pdf"), "viejo")
        XCTAssertTrue(exists("D/Documentos/a 2.pdf") && exists("D/tarde.pdf"))
    }

    /// Bloqueado en Finder: se dice antes, con su motivo, y no se intenta.
    func testLockedFilesAreAnnouncedAndLeftAlone() async throws {
        try write("D/a.pdf")
        let locked = try write("D/fijo.pdf")
        try fm.setAttributes([.immutable: true], ofItemAtPath: locked.path)
        defer { try? fm.setAttributes([.immutable: false], ofItemAtPath: locked.path) }
        await store.prepare(folder("D"))
        guard case .review(let planned) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(planned.skipped.map(\.move.from.lastPathComponent), ["fijo.pdf"])
        XCTAssertEqual(planned.skipped.first?.problem, "Está bloqueado en Finder.")
        await store.confirm()
        guard case .done(let applied) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(applied.moved, 1)
        XCTAssertEqual(applied.failures, [])
        XCTAssertTrue(exists("D/fijo.pdf"))
    }

    func testReviewIsGroupedFromMoreToLess() async throws {
        for name in ["a.zip", "b.pdf", "c.pdf", "d.mp3"] { try write("D/\(name)") }
        try write("D/Documentos/c.pdf")
        await store.prepare(folder("D"))
        guard case .review(let planned) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        let groups = planned.approved.byGroup
        XCTAssertEqual(groups.map(\.name), ["Documentos", "Audio", "Comprimidos"])
        XCTAssertEqual(groups.map(\.moves.count), [2, 1, 1])
        XCTAssertEqual(groups.map(\.hasRenames), [true, false, false])
        XCTAssertTrue(planned.skipped.isEmpty)
    }

    /// El aviso de permiso puede cerrar el panel: lo que se está leyendo o moviendo se conserva; lo ya visto, no.
    func testClosingThePanelKeepsOnlyWhatIsUnfinished() async throws {
        try write("D/a.pdf")
        let store = store!, folder = folder("D")
        let reading = Task { await store.prepare(folder) }
        while store.quick == nil { await Task.yield() }
        store.panelClosed()
        await reading.value
        guard case .review = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }

        let work = Task { await store.confirm() }
        while store.quick?.step != .working { await Task.yield() }
        store.panelClosed()
        await work.value
        guard case .done = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        store.panelClosed()
        XCTAssertNil(store.quick)
    }

    func testWhatWouldBeSkippedIsNotTried() async throws {
        try write("D/a.pdf")
        let path = home.appending(path: "D").path
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) }
        await store.prepare(folder("D"))
        guard case .review(let planned) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(planned.count { $0.problem != nil }, 1)
        let revision = store.revision
        await store.confirm()
        XCTAssertEqual(store.quick?.step, .review(planned))
        XCTAssertEqual(store.revision, revision)
    }

    func testTwoAtOnceKeepTheHistory() async throws {
        try write("A/a.pdf")
        try write("B/b.pdf")
        let store = store!, a = home.appending(path: "A"), b = home.appending(path: "B")
        let first = try await moves("A"), second = try await moves("B")
        async let one = store.apply(first, in: a)
        async let two = store.apply(second, in: b)
        let results = try await [one, two]
        XCTAssertEqual(results.count { $0 == nil }, 1)
        XCTAssertEqual(store.history.count, 1)
        XCTAssertFalse(store.isWorking)
        _ = results[0] == nil ? try await store.apply(first, in: a) : try await store.apply(second, in: b)
        XCTAssertEqual(Set(store.history.map(\.folder)), [a, b])
    }

    func testChangesAfterTheReviewNeverOverwrite() async throws {
        try write("D/a.pdf", "nuevo")
        try write("D/b.pdf")
        try write("D/c.pdf")
        await store.prepare(folder("D"))
        try write("D/Documentos/a.pdf", "ajeno")
        try fm.removeItem(at: home.appending(path: "D/b.pdf"))
        await store.confirm()
        guard case .done(let applied) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(applied.moved, 1)
        XCTAssertEqual(applied.failures, ["a.pdf", "b.pdf"])
        XCTAssertEqual(text("D/a.pdf"), "nuevo")
        XCTAssertEqual(text("D/Documentos/a.pdf"), "ajeno")
    }

    func testNothingMovedLeavesNoTrace() async throws {
        let file = try write("D/a.pdf")
        await store.prepare(folder("D"))
        try fm.removeItem(at: file)
        await store.confirm()
        XCTAssertEqual(store.quick?.step, .notOrganized(nil))
        XCTAssertFalse(exists("D/Documentos"))
        XCTAssertTrue(store.history.isEmpty)
    }

    func testUndoRevertsItsOwnSession() async throws {
        try write("Otra/z.zip")
        try write("D/a.pdf")
        await store.prepare(folder("D"))
        await store.confirm()
        // La ventana ordena otra carpeta mientras el panel enseña «Hecho».
        _ = try await store.apply(moves("Otra"), in: home.appending(path: "Otra"))
        await store.undoQuick()
        XCTAssertEqual(store.quick?.step, .undone(.init(moved: 1)))
        XCTAssertTrue(exists("D/a.pdf") && exists("Otra/Comprimidos/z.zip"))
        XCTAssertEqual(store.history.map(\.folder.lastPathComponent), ["Otra"])
    }

    func testLastSessionIsOfferedOnlyInItsFolder() async throws {
        try write("A/a.pdf")
        try write("B/b.pdf")
        _ = try await store.apply(moves("A"), in: home.appending(path: "A"))
        await store.prepare(folder("B"))
        XCTAssertNil(store.undoable)
        await store.prepare(folder("A"))
        XCTAssertEqual(store.quick?.step, .empty)
        XCTAssertNotNil(store.undoable)
        await store.undoQuick()
        XCTAssertTrue(exists("A/a.pdf"))
        XCTAssertNil(store.undoable)
    }

    /// Ordenar otra carpeta después no quita el «Deshacer» de la primera.
    func testEachFolderKeepsItsOwnUndo() async throws {
        for path in ["A/a.pdf", "B/b.pdf"] { try write(path) }
        for name in ["A", "B"] {
            await store.prepare(folder(name))
            await store.confirm()
        }
        XCTAssertEqual(store.last(in: home.appending(path: "A"))?.folder.lastPathComponent, "A")
        await store.prepare(folder("A"))
        XCTAssertEqual(store.undoable?.folder.lastPathComponent, "A")
        await store.undoQuick()
        XCTAssertTrue(exists("A/a.pdf"))
        XCTAssertFalse(exists("B/b.pdf"))
    }

    func testUndoTellsWhatIsMissingAndWhatFailed() async throws {
        for name in ["a.pdf", "b.pdf", "c.zip"] { try write("D/\(name)") }
        await store.prepare(folder("D"))
        await store.confirm()
        try fm.removeItem(at: home.appending(path: "D/Documentos/a.pdf"))
        let locked = home.appending(path: "D/Comprimidos/c.zip").path
        try fm.setAttributes([.immutable: true], ofItemAtPath: locked)
        await store.undoQuick()
        XCTAssertEqual(store.quick?.step, .undone(.init(moved: 1, failures: ["c.zip"], missing: ["a.pdf"])))
        try fm.setAttributes([.immutable: false], ofItemAtPath: locked)
        await store.undoQuick()
        XCTAssertEqual(store.quick?.step, .undone(.init(moved: 1)))
        XCTAssertTrue(exists("D/b.pdf") && exists("D/c.zip"))
        XCTAssertTrue(store.history.isEmpty)
    }

    func testOnlyTheLastChosenFolderCounts() async throws {
        for number in 0..<400 { try write("A/\(number).pdf") }
        try write("B/b.zip")
        let store = store!, a = folder("A")
        let first = Task { await store.prepare(a) }
        while store.quick == nil { await Task.yield() }
        await store.prepare(folder("B"))
        await first.value
        guard case .review(let planned) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
        XCTAssertEqual(store.quick?.folder, folder("B"))
        XCTAssertEqual(planned.map(\.move.from.lastPathComponent), ["b.zip"])
    }

    func testEmptyDeniedAndMissingFoldersAreToldApart() async throws {
        let closed = home.appending(path: "Cerrada")
        for url in [home.appending(path: "Vacía"), closed] { try fm.createDirectory(at: url, withIntermediateDirectories: true) }
        await store.prepare(folder("Vacía"))
        XCTAssertEqual(store.quick?.step, .empty)

        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: closed.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed.path) }
        await store.prepare(folder("Cerrada"))
        guard case .unreadable(_, needsPermission: true) = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }

        try write("Repo/.git/HEAD")
        for name in ["No existe", "Repo"] {
            await store.prepare(folder(name))
            guard case .unreadable(_, needsPermission: false) = store.quick?.step else { return XCTFail("\(name): \(String(describing: store.quick))") }
        }
    }

    func testPermissionErrorsAreRecognized() {
        func posix(_ code: POSIXErrorCode) -> Error { NSError(domain: NSPOSIXErrorDomain, code: Int(code.rawValue)) }
        // Así llega lo que niega macOS (EPERM) y lo que niegan los permisos del archivo (EACCES).
        for code in [POSIXErrorCode.EPERM, .EACCES] {
            XCTAssertTrue(posix(code).isPermissionDenied)
            XCTAssertTrue(CocoaError(.fileReadUnknown, userInfo: [NSUnderlyingErrorKey: posix(code)]).isPermissionDenied)
        }
        XCTAssertTrue(CocoaError(.fileReadNoPermission).isPermissionDenied)
        XCTAssertFalse(CocoaError(.fileReadNoSuchFile, userInfo: [NSUnderlyingErrorKey: posix(.ENOENT)]).isPermissionDenied)
        XCTAssertFalse(BrisaError("otro").isPermissionDenied)
    }

    func testNothingIsLoadedUntilAsked() async throws {
        try write("D/a.pdf")
        _ = try await store.apply(moves("D"), in: home.appending(path: "D"))
        let fresh = OrganizerStore(organizer: Organizer(home: home, historyURL: home.appending(path: "historial.json")))
        XCTAssertNil(fresh.quick)
        XCTAssertTrue(fresh.history.isEmpty)
        await fresh.loadHistory()
        XCTAssertEqual(fresh.history, store.history)
    }

    func testRevisionChangesAfterApplyingAndUndoing() async throws {
        try write("D/a.pdf")
        let start = store.revision
        _ = try await store.apply(moves("D"), in: home.appending(path: "D"))
        let applied = store.revision
        XCTAssertGreaterThan(applied, start)
        _ = try await store.undo(XCTUnwrap(store.history.last))
        XCTAssertGreaterThan(store.revision, applied)
    }

    func testLeavingForgetsAReviewButNotTheWork() async throws {
        try write("D/a.pdf")
        await store.prepare(folder("D"))
        store.reset()
        XCTAssertNil(store.quick)
        await store.confirm()
        XCTAssertTrue(exists("D/a.pdf"))

        await store.prepare(folder("D"))
        let store = store!, work = Task { await store.confirm() }
        while store.quick?.step != .working { await Task.yield() }
        store.reset()
        await work.value
        guard case .done = store.quick?.step else { return XCTFail("\(String(describing: store.quick))") }
    }
}
