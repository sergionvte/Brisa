import XCTest

final class OrphansTests: XCTestCase {
    private var home: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        home = fm.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString)")
        for path in ["Application Support/com.docker.install", "Containers/com.docker.docker", "Containers/com.apple.Notes",
                     "Application Support/com.foo.helper", "Application Support/Claude", "Caches/com.docker.docker",
                     "Application Support/net.externa.app", "Application Support/com.mini.app"] {
            let url = home.appending(path: "Library/" + path)
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(count: path.contains("mini") ? 10 : 2_000_000).write(to: url.appending(path: "datos"))
        }
    }
    override func tearDownWithError() throws { try fm.removeItem(at: home) }

    private func orphans(_ installed: Set<String> = ["com.foo.app"], docker: String? = nil) -> Orphans {
        let home = home!
        return Orphans(installed: installed) { id in
            switch id {
            case "net.externa.app": [URL(filePath: "/Volumes/Externo/App.app")]
            case "com.docker.docker": docker.map { [home.appending(path: $0)] } ?? []
            default: []
            }
        }
    }
    private var policy: SafetyPolicy { SafetyPolicy(home: home, temporaryRoots: []) }

    func testOnlyOffersIdentifiersWithNoAppFromThatMaker() {
        let items = orphans().scan(policy: policy)
        XCTAssertEqual(Set(items.map(\.name)), ["com.docker.install", "com.docker.docker"])
        XCTAssertTrue(items.allSatisfy { !$0.isSuggested && $0.category == .orphans })
        XCTAssertEqual(items.count, 2, "las cachés ya salen en su categoría")
    }

    func testACopyInsideItsOwnLeftoversIsNotAnInstalledApp() {
        func names(_ path: String) -> Set<String> { Set(orphans(docker: path).scan(policy: policy).map(\.name)) }
        let both: Set = ["com.docker.install", "com.docker.docker"]
        XCTAssertEqual(names("Library/Application Support/com.docker.install/in_progress/Docker.app"), both)
        XCTAssertEqual(names(".Trash/Docker.app"), both)
        XCTAssertEqual(names("Library/Application Support/Otra/Docker.app"), ["com.docker.install"])
        XCTAssertEqual(names("Descargas/Docker.app"), ["com.docker.install"])
    }

    func testNamesAPersonCanRecognise() {
        for (id, name) in ["com.vieja.AppBorrada": "AppBorrada", "com.spotify.client": "Spotify", "com.docker.install": "Docker", "com.tinyspeck.slackmacgap.savedState": "Slackmacgap",
                           "com.google.Chrome.helper": "Chrome", "Mi carpeta": "Mi carpeta"] { XCTAssertEqual(Orphans.readableName(id), name) }
    }

    func testReinstallingTheAppBeforeCleaningSavesItsData() {
        let log = Log()
        func clean(_ orphans: Orphans) -> CleanupReport {
            Cleaner(policy: policy, operations: FileOperations(trash: { log.add($0.lastPathComponent) }, delete: { _ in }, deleteSimulator: { _ in }),
                    orphans: orphans).run(self.orphans().scan(policy: policy), running: [])
        }
        XCTAssertEqual(clean(orphans(["com.docker.docker"])).failures.count, 2)
        XCTAssertEqual(log.entries, [])
        XCTAssertTrue(clean(orphans()).failures.isEmpty)
        XCTAssertEqual(Set(log.entries), ["com.docker.install", "com.docker.docker"])
    }

    func testRuntimesAreParsedNeverSuggestedAndBlockedWhenInUse() throws {
        let runtimes = #"""
        {"A":{"identifier":"A","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.iOS-27-2","build":"24B1","sizeBytes":8000,"deletable":true,"lastUsedAt":"2026-12-22T22:12:40Z"},
         "B":{"identifier":"B","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.watchOS-27-2","build":"24S1","sizeBytes":3000,"deletable":true},
         "C":{"identifier":"C","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.tvOS-27-2","build":"24T1","sizeBytes":1,"deletable":false}}
        """#
        let devices = #"{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-2":[{"udid":"X","name":"iPhone","state":"Booted"}],"com.apple.CoreSimulator.SimRuntime.watchOS-27-2":[{"udid":"Y","name":"Watch","state":"Shutdown"}]}}"#
        let items = try Simulators.parseRuntimes(Data(runtimes.utf8), devices: Data(devices.utf8))
        XCTAssertEqual(items.map(\.name), ["iOS 27.2 (24B1)", "watchOS 27.2 (24S1)"])
        XCTAssertNotNil(items[0].blockedReason)
        XCTAssertNil(items[1].blockedReason)
        XCTAssertTrue(items[1].detail.contains("no consta ningún uso"))
        XCTAssertTrue(items[1].detail.contains("1 simulador"))
        XCTAssertTrue(items.allSatisfy { !$0.isSuggested && $0.fate == .lost })
    }
}
