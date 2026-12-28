import XCTest

final class OrganizerTests: XCTestCase {
    private var home: URL!
    private let fm = FileManager.default
    private var organizer: Organizer { Organizer(home: home, historyURL: home.appending(path: "historial.json")) }

    override func setUpWithError() throws {
        home = fm.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString)")
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try fm.removeItem(at: home) }

    @discardableResult private func write(_ path: String, _ text: String = "x") throws -> URL {
        let url = home.appending(path: path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }
    private func text(_ path: String) -> String? { try? String(contentsOf: home.appending(path: path), encoding: .utf8) }
    private func groups(_ plan: Organizer.Plan) -> [String: String] {
        Dictionary(uniqueKeysWithValues: plan.moves.map { ($0.from.lastPathComponent, $0.group) })
    }

    func testFilesAreGroupedAndUnsafeOnesLeftAlone() throws {
        for name in ["foto.HEIC", "video.mov", "tesis.pdf", "app.ts", "a.zip", "b.dmg", "raro.xyz", "sinextension",
                     ".oculto", "bajando.crdownload"] { try write("Descargas/\(name)") }
        try write("Descargas/carpeta/dentro.pdf")
        try fm.createSymbolicLink(at: home.appending(path: "Descargas/enlace.pdf"), withDestinationURL: home.appending(path: "Descargas/tesis.pdf"))
        let plan = try organizer.plan(home.appending(path: "Descargas"), mode: .files)
        XCTAssertEqual(groups(plan), ["foto.HEIC": "Imágenes", "video.mov": "Videos", "tesis.pdf": "Documentos", "app.ts": "Código",
                                      "a.zip": "Comprimidos", "b.dmg": "Ejecutables", "raro.xyz": "Otros", "sinextension": "Otros"])
    }

    func testApplyNeverOverwritesAndUndoRestoresEverything() throws {
        try write("D/a.pdf", "nuevo")
        try write("D/Documentos/a.pdf", "viejo")
        try write("D/b.zip", "zip")
        let folder = home.appending(path: "D")
        let result = try organizer.apply(organizer.plan(folder, mode: .files).moves, in: folder)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(text("D/Documentos/a.pdf"), "viejo")
        XCTAssertEqual(text("D/Documentos/a 2.pdf"), "nuevo")
        XCTAssertEqual(text("D/Comprimidos/b.zip"), "zip")

        let session = try XCTUnwrap(organizer.history().last)
        XCTAssertEqual(session.moves.count, 2)
        try write("D/b.zip", "otro")
        XCTAssertEqual(try organizer.undo(session), .init(moved: 2))
        XCTAssertEqual(text("D/a.pdf"), "nuevo")
        XCTAssertEqual(text("D/b.zip"), "otro", "deshacer tampoco pisa")
        XCTAssertEqual(text("D/b 2.zip"), "zip")
        XCTAssertEqual(text("D/Documentos/a.pdf"), "viejo")
        XCTAssertFalse(fm.fileExists(atPath: home.appending(path: "D/Comprimidos").path))
        XCTAssertTrue(organizer.history().isEmpty)
    }

    /// Un corte a medias deja en el historial archivos que nunca se movieron: siguen en su sitio, no faltan.
    func testUndoAfterAnInterruptionOnlyCountsWhatIsGone() throws {
        for name in ["a.pdf", "b.pdf", "c.pdf"] { try write("D/\(name)") }
        let folder = home.appending(path: "D"), moves = try organizer.plan(folder, mode: .files).moves
        let session = OrganizerSession(folder: folder, moves: moves, createdFolders: [])
        try fm.createDirectory(at: folder.appending(path: "Documentos"), withIntermediateDirectories: true)
        try fm.moveItem(at: moves[0].from, to: moves[0].to)
        try fm.removeItem(at: moves[1].from)
        XCTAssertEqual(try organizer.undo(session), .init(moved: 1, missing: ["b.pdf"]))
        XCTAssertEqual(text("D/a.pdf"), "x")
    }

    func testRefusesDangerousFolders() throws {
        try write("repo/.git/HEAD")
        try write("Library/Preferences/x.plist")
        for path in ["", "Library/Preferences", "Library", "repo", ".ssh"] {
            XCTAssertThrowsError(try organizer.plan(home.appending(path: path), mode: .files), path)
        }
        XCTAssertThrowsError(try organizer.plan(URL(filePath: "/Applications"), mode: .files))
    }

    func testProjectsByFramework() throws {
        try write("Dev/web/package.json", #"{"dependencies":{"next":"1","react":"1"}}"#)
        try write("Dev/web/next.config.js")
        try write("Dev/api/requirements.txt", "fastapi")
        try write("Dev/api/main.py")
        try write("Dev/todo/manage.py")
        try write("Dev/todo/package.json", #"{"dependencies":{"react":"1"}}"#)
        try write("Dev/app/App.xcodeproj/project.pbxproj")
        try write("Dev/notas/ideas.txt")
        try write("Dev/copia/.git", "gitdir: /x")
        try write("Dev/copia/go.mod")
        try write("Dev/principal/.git/worktrees/copia/HEAD")
        try write("Dev/go/go.mod")
        try write("Dev/Rust/viejo/Cargo.toml")
        let plan = try organizer.plan(home.appending(path: "Dev"), mode: .projects)
        XCTAssertEqual(groups(plan), ["web": "Next.js", "api": "FastAPI", "todo": "Fullstack", "app": "Swift", "go": "Proyectos Go"])
        XCTAssertEqual(Set(plan.skipped.map(\.name)), ["notas", "copia", "principal"])
    }
}
