import XCTest

final class DryRunTests: XCTestCase {
    private var home: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        home = fm.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString)")
        for path in ["Library/Caches/com.foo.app/a", "Library/Caches/com.bar.app/a", ".Trash/b/x", "Dev/web/node_modules/x", "D/a.pdf/", "D/z"] {
            try fm.createDirectory(at: home.appending(path: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data("{}".utf8).write(to: home.appending(path: "Dev/web/package.json"))
        try Data("x".utf8).write(to: home.appending(path: "D/a.pdf"))
    }
    override func tearDownWithError() throws {
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.appending(path: "Library/Caches").path)
        try fm.removeItem(at: home)
    }
    private func snapshot() -> [String] { (fm.enumerator(atPath: home.path)?.allObjects as? [String] ?? []).sorted() }

    func testSimulationTouchesNothingAndPredictsWhatIsSkipped() throws {
        let before = snapshot()
        let cleaner = Cleaner(policy: SafetyPolicy(home: home, temporaryRoots: []), operations: .dryRun)
        func item(_ path: String, _ category: CleanupCategory) -> CleanupItem {
            CleanupItem(name: path, detail: "", bytes: 1, category: category, target: .file(home.appending(path: path)))
        }
        let report = cleaner.run([item("Library/Caches/com.foo.app", .caches), item("Library/Caches/com.bar.app", .caches), item(".Trash/b", .trash)],
                                 running: [RunningApp(bundleID: "com.bar.app", name: "Bar")])
        XCTAssertEqual(report.trashedBytes, 1)
        XCTAssertEqual(report.freedBytes, 1)
        XCTAssertEqual(report.failures.map(\.name), ["Library/Caches/com.bar.app"])

        let finder = DevFolders(home: home)
        let folders = try finder.scan(home.appending(path: "Dev"))
        XCTAssertEqual(folders.count, 1)
        XCTAssertTrue(finder.remove(folders, trash: FileOperations.dryRun.trash).failures.isEmpty)
        XCTAssertEqual(snapshot(), before)
    }

    func testSimulationNoticesMissingPermission() throws {
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: home.appending(path: "Library/Caches").path)
        XCTAssertThrowsError(try FileOperations.dryRun.trash(home.appending(path: "Library/Caches/com.foo.app")))
    }

    func testOrganizerSimulationNoticesChanges() throws {
        let organizer = Organizer(home: home, historyURL: home.appending(path: "h.json"))
        let move = try XCTUnwrap(organizer.plan(home.appending(path: "D"), mode: .files).moves.first)
        XCTAssertNil(organizer.problem(with: move))
        try fm.removeItem(at: move.from)
        XCTAssertNotNil(organizer.problem(with: move))
        XCTAssertFalse(fm.fileExists(atPath: move.to.deletingLastPathComponent().path))
    }
}
