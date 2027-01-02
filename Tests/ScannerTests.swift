import XCTest

final class ScannerTests: XCTestCase {
    private var home: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws { home = fm.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString)") }
    override func tearDownWithError() throws { try? fm.removeItem(at: home) }

    private func write(_ path: String, bytes: Int = 200_000) throws {
        let url = home.appending(path: path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: bytes).write(to: url)
    }

    func testScanSelectsSafeCachesAndLeavesTrashUnselected() throws {
        try write("Library/Caches/com.foo.app/a")
        try write("Library/Caches/com.bar.app/a")
        try write("Library/Caches/com.apple.helpd/a")
        try write("Library/Caches/com.apple.Safari/a")
        try write(".cache/uv/a")
        try write(".npm/_cacache/a")
        try write(".npm/otra/a")
        try write("Library/Developer/Xcode/Archives/2026-01-01/a")
        try write("Library/Logs/x.log")
        try write(".Trash/doc.pdf")
        let items = CleanupScanner(policy: SafetyPolicy(home: home, temporaryRoots: []), simulators: { [] })
            .scan(running: [RunningApp(bundleID: "com.bar.app", name: "Bar")])
        let byName = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0) })
        XCTAssertNil(byName["com.apple.helpd"])
        XCTAssertEqual(byName["com.apple.Safari"]?.isSuggested, true)
        // En ~/.cache conviven cachés con claves y modelos: se elige a mano y va a la papelera.
        XCTAssertEqual(byName["uv"]?.isSuggested, false)
        XCTAssertEqual(byName["uv"]?.needsThought, true)
        XCTAssertEqual(byName["uv"]?.fate, .trashed)
        XCTAssertEqual(byName["_cacache"]?.isSuggested, true)
        XCTAssertNil(byName["otra"])
        XCTAssertEqual(byName["2026-01-01"]?.isSuggested, false)
        XCTAssertEqual(byName["com.foo.app"]?.isSuggested, true)
        XCTAssertNotNil(byName["com.bar.app"]?.blockedReason)
        XCTAssertEqual(byName["com.bar.app"]?.isSuggested, false)
        XCTAssertEqual(byName["x.log"]?.isSuggested, true)
        XCTAssertEqual(byName["doc.pdf"]?.isSuggested, false)
        XCTAssertGreaterThanOrEqual(byName["com.foo.app"]!.bytes, 200_000)
    }

    /// Basta con algo reciente muy adentro para no ofrecer la carpeta; un enlace viejo no lleva fuera de ella.
    func testRecentFileDeepInsideKeepsTemporaryFolder() throws {
        let tmp = home.appending(path: "tmp"), deep = tmp.appending(path: "obra/a/b/c"), old = Date.now.addingTimeInterval(-10 * 86_400)
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: deep.appending(path: "dentro"))
        try FileManager.default.createSymbolicLink(at: tmp.appending(path: "obra/fuera"), withDestinationURL: URL(filePath: "/no/existe"))
        // Lo que se acaba de crear es viejo para quien mire dentro de diez días.
        let later = SafetyPolicy(home: home, temporaryRoots: [tmp], now: { .now.addingTimeInterval(10 * 86_400) })
        XCTAssertTrue(later.allowsTemporary(tmp.appending(path: "obra")))
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(9 * 86_400)], ofItemAtPath: deep.appending(path: "dentro").path)
        XCTAssertFalse(later.allowsTemporary(tmp.appending(path: "obra")))
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: deep.appending(path: "dentro").path)
        XCTAssertTrue(later.allowsTemporary(tmp.appending(path: "obra")))
        // Un canal de comunicación entre programas no es un archivo: la carpeta se queda.
        XCTAssertEqual(mkfifo(deep.appending(path: "canal").path, 0o600), 0)
        XCTAssertFalse(later.allowsTemporary(tmp.appending(path: "obra")))
    }

    func testOnlyOldTemporaryFilesAreOffered() throws {
        let tmp = home.appending(path: "tmp")
        try write("tmp/viejo/a"); try write("tmp/mixto/viejo"); try write("tmp/mixto/nuevo"); try write("tmp/nuevo"); try write("tmp/studentd/a", bytes: 0)
        // Lo recién copiado conserva su fecha antigua, pero acaba de llegar: hoy no se ofrece nada.
        try fm.setAttributes([.modificationDate: Date.now.addingTimeInterval(-400 * 86_400)], ofItemAtPath: tmp.appending(path: "viejo/a").path)
        XCTAssertFalse(SafetyPolicy(home: home, temporaryRoots: [tmp]).allowsTemporary(tmp.appending(path: "viejo")))
        // Dentro de 4 días, con dos que se han tocado la víspera.
        for path in ["mixto/nuevo", "nuevo"] { try fm.setAttributes([.modificationDate: Date.now.addingTimeInterval(3 * 86_400)], ofItemAtPath: tmp.appending(path: path).path) }
        var policy = SafetyPolicy(home: home, temporaryRoots: [tmp])
        policy.now = { .now.addingTimeInterval(4 * 86_400) }
        let items = CleanupScanner(policy: policy, simulators: { [] }).scan(running: [])
        // Lo vacío no se enseña: suele ser de un servicio de macOS.
        XCTAssertTrue(policy.allowsTemporary(tmp.appending(path: "studentd")))
        XCTAssertEqual(items.map(\.name), ["viejo"])
        XCTAssertEqual(items.first?.category, .temporary)
        XCTAssertEqual(items.first?.isSuggested, false)
        XCTAssertEqual(items.first?.fate, .trashed)

        // Si se vuelve a usar entre el análisis y la limpieza, se salva.
        try write("tmp/viejo/reciente")
        try fm.setAttributes([.modificationDate: Date.now.addingTimeInterval(3 * 86_400)], ofItemAtPath: tmp.appending(path: "viejo/reciente").path)
        let report = Cleaner(policy: policy, operations: FileOperations(
            trash: { _ in XCTFail("no debía moverse") }, delete: { _ in }, deleteSimulator: { _ in })).run(items, running: [])
        XCTAssertEqual(report.failures.count, 1)
    }

    func testRunningMatchCoversHelpersAndUpdaters() {
        let running = [RunningApp(bundleID: "notion.id", name: "Notion"),
                       RunningApp(bundleID: "com.anthropic.claudefordesktop", name: "Claude")]
        XCTAssertTrue(RunningApp.owns(folder: "notion-updater", in: running))
        XCTAssertTrue(RunningApp.owns(folder: "com.anthropic.claudefordesktop.ShipIt", in: running))
        XCTAssertFalse(RunningApp.owns(folder: "JetBrains", in: running))
        XCTAssertTrue(RunningApp.owns(folder: "Google", in: [RunningApp(bundleID: "com.google.Chrome", name: "Google Chrome")]))
        XCTAssertTrue(RunningApp.owns(folder: "BraveSoftware", in: [RunningApp(bundleID: "com.brave.Browser", name: "Brave Browser")]))
        XCTAssertFalse(RunningApp.owns(folder: "BraveSoftware", in: running))
        XCTAssertFalse(RunningApp.owns(folder: "pip", in: [RunningApp(bundleID: "", name: "")]))
    }

    func testSimulatorsAreParsedNeverSuggestedAndBootedOnesBlocked() throws {
        let json = #"{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-2":[{"udid":"A","name":"iPhone 17","state":"Shutdown","dataPathSize":9000},{"udid":"B","name":"iPhone Air","state":"Booted","dataPathSize":50}]}}"#
        let items = try Simulators.parse(Data(json.utf8))
        XCTAssertEqual(items.map(\.name), ["iPhone 17", "iPhone Air"])
        XCTAssertEqual(items[0].detail, "iOS 27.2")
        XCTAssertEqual(items[0].bytes, 9000)
        XCTAssertFalse(items[0].isSuggested)
        XCTAssertNil(items[0].blockedReason)
        XCTAssertNotNil(items[1].blockedReason)
    }

    func testLeftoversMatchExactIdentifierAndFlagPossibleData() throws {
        try write("Library/Caches/com.foo.app/a")
        try write("Library/Preferences/com.foo.app.plist")
        try write("Library/Containers/com.foo.app/Data/Documents/novela")
        try write("Library/Application Support/Foo/db")
        try write("Library/Caches/com.foo.app2/a")
        let app = InstalledApp(name: "Foo", bundleID: "com.foo.app", url: URL(filePath: "/Applications/Foo.app"))
        let found = Uninstaller(home: home).leftovers(of: app, installed: [app])
        XCTAssertEqual(Set(found.map { $0.url.lastPathComponent }), ["com.foo.app", "com.foo.app.plist", "Foo"])
        XCTAssertEqual(found.count, 4)
        XCTAssertEqual(found.filter(\.mayHoldData).count, 2)

        let copy = InstalledApp(name: "Foo", bundleID: "com.foo.app", url: home.appending(path: "Applications/Foo.app"))
        XCTAssertTrue(Uninstaller(home: home).leftovers(of: app, installed: [app, copy]).isEmpty)
        let noID = InstalledApp(name: "", bundleID: "", url: URL(filePath: "/Applications/X.app"))
        XCTAssertTrue(Uninstaller(home: home).leftovers(of: noID, installed: [noID]).isEmpty)
    }

    func testSizeMatchesFileManagerAndIgnoresLinks() throws {
        let manager = FileManager.default, base = manager.temporaryDirectory.appending(path: "brisa-\(UUID())")
        defer { try? manager.removeItem(at: base) }
        let folder = base.appending(path: "carpeta"), deep = folder.appending(path: "a/b c/ñ")
        try manager.createDirectory(at: deep, withIntermediateDirectories: true)
        try Data(count: 3_000_000).write(to: base.appending(path: "fuera"))
        try Data(repeating: 7, count: 1_234_567).write(to: deep.appending(path: "grande"))
        try Data(repeating: 7, count: 10).write(to: folder.appending(path: ".oculto"))
        try manager.createSymbolicLink(at: folder.appending(path: "enlace"), withDestinationURL: base.appending(path: "fuera"))
        let files = [deep.appending(path: "grande"), folder.appending(path: ".oculto")]
        let expected = try files.reduce(Int64(0)) { $0 + Int64(try $1.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize ?? 0) }
        XCTAssertGreaterThan(expected, 1_234_567)
        XCTAssertEqual(CleanupScanner.size(of: folder), expected)
        XCTAssertEqual(CleanupScanner.size(of: files[0]), expected - CleanupScanner.size(of: files[1]))
        XCTAssertEqual(CleanupScanner.size(of: base.appending(path: "no existe")), 0)
    }

    func testMeasuringStopsWhenNobodyWaits() async throws {
        let started = Date.now
        // El sistema entero tarda muchos segundos; cancelado, casi nada.
        let task = Task { await inBackground { CleanupScanner.size(of: URL(filePath: "/System")) } }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        _ = await task.value
        XCTAssertLessThan(Date.now.timeIntervalSince(started), 1)
    }

    func testInstalledAppsAreMeasuredAgainOnlyAfterAnUpdate() {
        let url = URL(filePath: "/Applications/Foo.app"), old = Date(timeIntervalSince1970: 1)
        let known = [InstalledApp(name: "Foo", bundleID: "com.foo", url: url, updated: old, bytes: 42)]
        func now(_ date: Date?) -> Int64 { InstalledApp(name: "Foo", bundleID: "com.foo", url: url, updated: date).keepingSize(from: known).bytes }
        XCTAssertEqual(now(old), 42)
        XCTAssertEqual(now(.now), 0)
        XCTAssertEqual(now(nil), 0)
    }
}
