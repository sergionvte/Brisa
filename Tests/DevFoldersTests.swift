import XCTest

final class DevFoldersTests: XCTestCase {
    private var home: URL!
    private let fm = FileManager.default
    private var finder: DevFolders { DevFolders(home: home) }

    override func setUpWithError() throws {
        home = fm.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString)")
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try fm.removeItem(at: home) }

    private func write(_ path: String) throws {
        let url = home.appending(path: path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
    }
    private func git(_ arguments: String...) throws {
        let result = try Shell.run("/usr/bin/git", ["-C", home.appending(path: "Dev/repo").path, "-c", "user.name=t", "-c", "user.email=t@t.test"] + arguments)
        XCTAssertEqual(result.status, 0, arguments.joined(separator: " "))
    }
    private func found(_ path: String = "Dev") throws -> [String: DevFolder] {
        let base = home.resolvingSymlinksInPath().path + "/" + path + "/"
        return try Dictionary(uniqueKeysWithValues: finder.scan(home.appending(path: path)).filter { !$0.isShared }.map {
            ($0.url.resolvingSymlinksInPath().path.replacingOccurrences(of: base, with: ""), $0)
        })
    }

    func testFindsEachLanguageOnlyNextToItsProjectFile() throws {
        for path in ["py/.venv/pyvenv.cfg", "web/package.json", "web/node_modules/a/package.json", "web/node_modules/a/node_modules/b/x",
                     "web/.next/x", "go/go.mod", "go/vendor/modules.txt", "rs/Cargo.toml", "rs/target/x", "mvn/pom.xml", "mvn/target/x",
                     "kt/build.gradle.kts", "kt/build/x", "sw/Package.swift", "sw/.build/x", "cs/App.csproj", "cs/obj/x", "php/composer.json",
                     "php/vendor/autoload.php", "cpp/build/CMakeCache.txt",
                     // Mismos nombres sin nada que diga que se regeneran:
                     "fotos/build/x", "fotos/target/x", "fotos/vendor/x", "fotos/.venv/x", "fotos/env/x", "fotos/bin/x"] { try write("Dev/" + path) }
        XCTAssertEqual(Set(try found().keys), ["py/.venv", "web/node_modules", "web/.next", "go/vendor", "rs/target", "mvn/target", "kt/build",
                                               "sw/.build", "cs/obj", "php/vendor", "cpp/build"])
    }

    func testFoldersTrackedByGitAreNotOffered() throws {
        try write("Dev/repo/go.mod"); try write("Dev/repo/vendor/modules.txt")
        try git("init", "-q")
        XCTAssertNotNil(try found()["repo/vendor"])
        try git("add", "."); try git("commit", "-qm", "a")
        XCTAssertNil(try found()["repo/vendor"])
    }

    func testGitReportsWorkThatWouldBeLost() throws {
        try write("Dev/repo/a.txt")
        try git("init", "-q"); try git("add", "."); try git("commit", "-qm", "a")
        try write("Dev/repo/b.txt")
        let item = try XCTUnwrap(found()["repo/.git"])
        XCTAssertEqual(item.git, GitState(changes: 1, unpushed: 1, hasRemote: false))
        XCTAssertNil(item.blockedReason)

        try write("Dev/repo/.git/worktrees/copia/HEAD")
        XCTAssertNotNil(try found()["repo/.git"]?.blockedReason)
        XCTAssertFalse(finder.canRemove(item.url))
        try write("Dev/copia/.git")
        XCTAssertNil(try found()["copia/.git"], "el .git de una copia de trabajo es un archivo")
    }

    func testCanRemoveIsCheckedAgainAndLimitedToHome() throws {
        try write("Dev/rs/Cargo.toml"); try write("Dev/rs/target/x"); try write("Library/rs/Cargo.toml"); try write("Library/rs/target/x")
        try write(".git/HEAD"); try write("go/pkg/mod/x"); try write("Dev/enlace/Cargo.toml")
        try fm.createSymbolicLink(at: home.appending(path: "Dev/enlace/target"), withDestinationURL: home.appending(path: "Library"))
        func can(_ path: String) -> Bool { finder.canRemove(home.appending(path: path)) }
        XCTAssertTrue(can("Dev/rs/target"))
        XCTAssertTrue(can("go/pkg/mod"))
        for path in ["Library/rs/target", ".git", "Dev/rs", "Dev/enlace/target", "go/pkg", ""] { XCTAssertFalse(can(path), path) }
        try fm.removeItem(at: home.appending(path: "Dev/rs/Cargo.toml"))
        XCTAssertFalse(can("Dev/rs/target"))
    }

    func testEmptyingTrashHandlesReadOnlyFolders() throws {
        try write("mod/paquete/x")
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: home.appending(path: "mod/paquete").path)
        try FileOperations.live.delete(home.appending(path: "mod"))
        XCTAssertFalse(fm.fileExists(atPath: home.appending(path: "mod").path))
    }
}
