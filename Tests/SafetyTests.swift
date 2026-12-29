import XCTest

final class SafetyTests: XCTestCase {
    private var home: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        home = fm.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString)")
        for dir in ["Library/Caches/com.foo.app", "Library/Logs", "Documents/tesis", ".Trash/viejo", "Library/Developer/Xcode/Archives/v1"] {
            try fm.createDirectory(at: home.appending(path: dir), withIntermediateDirectories: true)
        }
    }
    override func tearDownWithError() throws { try fm.removeItem(at: home) }

    private var policy: SafetyPolicy { SafetyPolicy(home: home, temporaryRoots: []) }
    private func url(_ path: String) -> URL { home.appending(path: path) }

    func testAllowsOnlyDirectChildrenOfKnownFolders() {
        XCTAssertTrue(policy.allowsTrash(url("Library/Caches/com.foo.app")))
        for path in ["Library/Caches", "Library", "", "Documents/tesis", "Documents",
                     "Library/Caches/com.foo.app/dentro", "Library/Caches/../../Documents",
                     "Library/Caches/.."] {
            XCTAssertFalse(policy.allowsTrash(url(path)), path)
        }
        XCTAssertFalse(policy.allowsTrash(URL(filePath: "/System/Library")))
    }

    func testRejectsAllowedFolderThatIsALinkToDocuments() throws {
        try fm.removeItem(at: url("Library/Logs"))
        try fm.createSymbolicLink(at: url("Library/Logs"), withDestinationURL: url("Documents"))
        XCTAssertFalse(policy.allowsTrash(url("Library/Logs/tesis")))
    }

    func testPermanentDeletionOnlyInsideTrash() {
        XCTAssertTrue(policy.allowsPermanentDelete(url(".Trash/viejo")))
        XCTAssertFalse(policy.allowsPermanentDelete(url(".Trash")))
        XCTAssertFalse(policy.allowsPermanentDelete(url("Library/Caches/com.foo.app")))
    }

    func testAppleLeftoversAreNeverUninstallable() {
        XCTAssertTrue(policy.allowsUninstall(url("Library/Containers/com.foo.app")))
        XCTAssertFalse(policy.allowsUninstall(url("Library/Containers/com.apple.Notes")))
        XCTAssertFalse(policy.allowsUninstall(url("Library/Containers")))
        XCTAssertTrue(policy.allowsUninstall(URL(filePath: "/Applications/Foo.app")))
        XCTAssertFalse(policy.allowsUninstall(URL(filePath: "/Applications/Utilities")))
        XCTAssertFalse(policy.allowsUninstall(URL(filePath: "/System/Applications/Mail.app")))
    }

    // MARK: Cleaner

    private func item(_ path: String, _ category: CleanupCategory = .caches, bytes: Int64 = 10, thought: Bool = false) -> CleanupItem {
        CleanupItem(name: path, detail: "", bytes: bytes, category: category, target: .file(url(path)), needsThought: thought)
    }

    private func cleaner(_ log: Log, failing: String? = nil) -> Cleaner {
        Cleaner(policy: policy, operations: FileOperations(
            trash: { url in
                if url.lastPathComponent == failing { throw CocoaError(.fileWriteNoPermission) }
                log.add("trash:" + url.lastPathComponent)
            },
            delete: { url in
                if url.lastPathComponent == failing { throw CocoaError(.fileWriteNoPermission) }
                log.add("delete:" + url.lastPathComponent)
            },
            deleteSimulator: { log.add("sim:" + $0) }))
    }

    func testRoutesEachCategoryToItsOperation() {
        let log = Log()
        let sim = CleanupItem(name: "iPhone", detail: "", bytes: 5, category: .simulators, target: .simulator("ABC"))
        let report = cleaner(log).run([item("Library/Caches/com.foo.app"), item(".Trash/viejo", .trash, bytes: 7), sim,
                                      item("Library/Developer/Xcode/Archives/v1", .xcode, bytes: 3, thought: true)], running: [])
        XCTAssertEqual(log.entries, ["delete:com.foo.app", "delete:viejo", "sim:ABC", "trash:v1"])
        XCTAssertEqual(report.trashedBytes, 3)
        XCTAssertEqual(report.freedBytes, 22)
        XCTAssertTrue(report.failures.isEmpty)
    }

    /// Aunque algo llegue mal clasificado, lo que no se puede volver a crear no se borra.
    func testOnlyRenewableFoldersSkipTheTrash() {
        XCTAssertTrue(policy.allowsFreeing(url("Library/Caches/com.foo.app")))
        for path in ["Library/Developer/Xcode/Archives/v1", "Library/Caches", "Documents/tesis", ".Trash/viejo"] { XCTAssertFalse(policy.allowsFreeing(url(path)), path) }
        let log = Log()
        XCTAssertEqual(cleaner(log).run([item("Library/Developer/Xcode/Archives/v1", .xcode)], running: []).failures.count, 1)
        XCTAssertEqual(log.entries, [])
    }

    /// De verdad, sobre el disco: libera la carpeta, y de un enlace solo quita el enlace.
    func testFreeingDeletesForRealWithoutFollowingLinks() throws {
        try fm.createSymbolicLink(at: url("Library/Caches/enlace"), withDestinationURL: url("Documents/tesis"))
        let report = Cleaner(policy: policy).run([item("Library/Caches/com.foo.app"), item("Library/Caches/enlace")], running: [])
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertFalse(url("Library/Caches/com.foo.app").existsWithoutFollowingLinks)
        XCTAssertFalse(url("Library/Caches/enlace").existsWithoutFollowingLinks)
        XCTAssertTrue(fm.fileExists(atPath: url("Documents/tesis").path))
    }

    func testRejectsDocumentsEvenIfAskedTo() {
        let log = Log()
        let report = cleaner(log).run([item("Documents/tesis"), item("Documents/tesis", .trash)], running: [])
        XCTAssertEqual(log.entries, [])
        XCTAssertEqual(report.failures.count, 2)
    }

    func testAppOpenedAfterScanKeepsItsCache() {
        let log = Log()
        let report = cleaner(log).run([item("Library/Caches/com.foo.app")],
                                      running: [RunningApp(bundleID: "com.foo.app", name: "Foo")])
        XCTAssertEqual(log.entries, [])
        XCTAssertEqual(report.failures.count, 1)
    }

    func testFailureDoesNotStopTheRestAndMissingFilesAreIgnored() throws {
        try fm.createDirectory(at: url("Library/Caches/otra"), withIntermediateDirectories: true)
        let log = Log()
        let report = cleaner(log, failing: "com.foo.app").run(
            [item("Library/Caches/com.foo.app"), item("Library/Caches/ya-no-existe"), item("Library/Caches/otra")], running: [])
        XCTAssertEqual(log.entries, ["delete:otra"])
        XCTAssertEqual(report.failures.count, 1)
        XCTAssertEqual(report.freedBytes, 10)
    }
}

final class Log: @unchecked Sendable {
    private(set) var entries: [String] = []
    func add(_ entry: String) { entries.append(entry) }
}
