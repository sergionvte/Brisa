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

    func testLinksPackagesAndHiddenFoldersAreNotSearched() throws {
        for path in ["web/package.json", "web/node_modules/x", "App.app/web/package.json", "App.app/web/node_modules/x", ".oculta/web/package.json", ".oculta/web/node_modules/x",
                     "con.punto/ñandú/package.json", "con.punto/ñandú/node_modules/x"] { try write("Dev/" + path) }
        try fm.createSymbolicLink(at: home.appending(path: "Dev/enlace"), withDestinationURL: home.appending(path: "Dev/web"))
        try write("Dev/otra/package.json")
        try fm.createSymbolicLink(at: home.appending(path: "Dev/otra/node_modules"), withDestinationURL: home.appending(path: "Dev/web/node_modules"))
        XCTAssertEqual(Set(try found().keys), ["web/node_modules", "con.punto/ñandú/node_modules"])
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

    /// Con un servidor que ya lo tiene todo, para contar solo lo que se perdería.
    func testCountsWorkOutsideTheBranches() throws {
        func state() throws -> GitState? { try found()["repo/.git"]?.git }
        try write("Dev/repo/a.txt")
        try git("init", "-q")
        XCTAssertEqual(try state(), GitState(changes: 1, hasRemote: false), "Sin ningún commit todavía")
        try git("add", "."); try git("commit", "-qm", "a")
        XCTAssertEqual(try Shell.run("/usr/bin/git", ["init", "-q", "--bare", home.appending(path: "servidor").path]).status, 0)
        try git("remote", "add", "origin", home.appending(path: "servidor").path)
        try git("push", "-q", "origin", "HEAD")
        XCTAssertEqual(try state(), GitState())
        XCTAssertEqual(try state()?.hasUnsavedWork, false)

        try git("checkout", "-q", "--detach"); try write("Dev/repo/b.txt"); try git("add", "."); try git("commit", "-qm", "b")
        XCTAssertEqual(try state(), GitState(unpushed: 1), "La HEAD suelta")
        try git("tag", "v1"); try git("checkout", "-q", "-")
        XCTAssertEqual(try state(), GitState(unpushed: 1), "Una etiqueta")
        try git("tag", "-d", "v1")
        XCTAssertEqual(try state(), GitState())

        try Data("cambio".utf8).write(to: home.appending(path: "Dev/repo/a.txt"))
        try git("stash", "-q")
        XCTAssertEqual(try state(), GitState(stashes: 1))
        XCTAssertEqual(try state()?.hasUnsavedWork, true)
    }

    /// Si Git no puede mirar, no se da nada por subido ni por recreable.
    func testABrokenRepositoryIsNeverTakenAsSafe() throws {
        try write("Dev/repo/go.mod"); try write("Dev/repo/vendor/modules.txt")
        try git("init", "-q"); try git("add", "."); try git("commit", "-qm", "a")
        try Data("[roto".utf8).write(to: home.appending(path: "Dev/repo/.git/config"))
        XCTAssertEqual(try found()["repo/.git"]?.git, GitState(isUnknown: true))
        XCTAssertNil(try found()["repo/vendor"])
    }

    func testCommandsWithInputNeverHang() throws {
        let big = Data(repeating: 65, count: 1 << 20)
        XCTAssertEqual(try Shell.run("/usr/bin/true", [], input: big).status, 0, "Acaba sin leerlo")
        XCTAssertEqual(try Shell.run("/bin/cat", [], input: big).output, big)
        let noisy = try Shell.run("/bin/sh", ["-c", "head -c 300000 /dev/zero | tr '\\0' x >&2; echo fin"], input: Data())
        XCTAssertEqual(noisy.errors.count, 300_000)
        XCTAssertEqual(String(decoding: noisy.output, as: UTF8.self), "fin\n")
        let start = Date.now
        XCTAssertNotEqual(try Shell.run("/bin/sleep", ["20"], input: Data(), limit: 0.3).status, 0)
        XCTAssertLessThan(Date.now.timeIntervalSince(start), 5)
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
