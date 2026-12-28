import XCTest

/// Lo que la interfaz calcula: reparto, orden y textos.
final class InterfaceTests: XCTestCase {
    private func item(_ name: String, _ bytes: Int64, _ category: CleanupCategory = .caches, blocked: String? = nil, thought: Bool = false) -> CleanupItem {
        CleanupItem(name: name, detail: "", bytes: bytes, category: category, target: .file(URL(filePath: "/\(name)")), blockedReason: blocked, needsThought: thought)
    }

    func testSplitSeparatesByItemAndLosesNothing() {
        let items = [item("a", 1), item("b", 2, blocked: "Abierta"), item("c", 4, .xcode), item("d", 8, .xcode, thought: true),
                     item("e", 16, .trash), item("f", 32, .simulators, blocked: "Encendido"), item("g", 64, .runtimes)]
        let split = CleanupSplit(items)
        XCTAssertEqual(split.ready.map(\.name), ["a", "c"])
        XCTAssertEqual(split.review.map(\.name), ["d", "e", "g"])
        XCTAssertEqual(split.blocked.map(\.name), ["b", "f"])
        XCTAssertEqual(split.ready.bytes + split.review.bytes + split.blocked.bytes, items.bytes)
        XCTAssertFalse(split.ready.contains { $0.category.isPermanent })
    }

    func testFrozenOrderKeepsPlacesAndAppendsNew() {
        struct Row: Identifiable, Equatable { let id: Int; var value = 0 }
        let rows = keepingOrder([Row(id: 9), Row(id: 3, value: 7), Row(id: 1)], [1, 2, 3])
        XCTAssertEqual(rows, [Row(id: 1), Row(id: 3, value: 7), Row(id: 9)])
        XCTAssertEqual(keepingOrder([Row(id: 2), Row(id: 1)], []).map(\.id), [2, 1])
    }

    func testMenuAppsPutUnusedFirstAndAlwaysShowTheHeaviest() {
        func app(_ id: Int, idle: Bool = false) -> MenuApps<Int>.Item { .init(id: id, isIdle: idle) }
        // Llegan de más a menos memoria.
        let some = MenuApps([app(1), app(2, idle: true), app(3), app(4), app(5, idle: true), app(6)])
        XCTAssertEqual(some.idle, [2, 5])
        XCTAssertEqual(some.heaviest, [1, 3, 4])
        let manyIdle = MenuApps((1...9).map { app($0, idle: $0 != 9) })
        XCTAssertEqual(manyIdle.idle, [1, 2, 3])
        XCTAssertEqual(manyIdle.heaviest, [9])
        XCTAssertEqual(MenuApps([app(1), app(2)]).heaviest, [1, 2])
        XCTAssertTrue(MenuApps<Int>([]).isEmpty)
    }

    func testCleanupPreviewTexts() {
        func row(_ megabytes: Int64, permanent: Bool = false, skipped: Bool = false) -> PreviewText.Row {
            .init(bytes: megabytes * 1_000_000, isPermanent: permanent, isSkipped: skipped)
        }
        let five = Int64(5_000_000).asSize, nine = Int64(9_000_000).asSize
        let trash = PreviewText.cleanup([row(2), row(3)])
        XCTAssertEqual(trash.title, "\(five) irán a la papelera")
        XCTAssertEqual(trash.action, "Mover a la papelera")
        XCTAssertTrue(trash.line.hasSuffix("Podrás recuperarlo hasta que vacíes la papelera."))

        let permanent = PreviewText.cleanup([row(9, permanent: true)])
        XCTAssertEqual(permanent.title, "\(nine) se borrarán para siempre")
        XCTAssertEqual(permanent.action, "Borrar para siempre")
        XCTAssertTrue(permanent.line.hasSuffix("No se podrá recuperar."))

        let mixed = PreviewText.cleanup([row(5), row(9, permanent: true), row(700, skipped: true)])
        XCTAssertEqual(mixed.title, "\(five) irán a la papelera y \(nine) se borrarán para siempre")
        XCTAssertEqual(mixed.action, "Limpiar y borrar")

        // Si lo irreversible se va a saltar, no se anuncia.
        XCTAssertEqual(PreviewText.cleanup([row(5), row(9, permanent: true, skipped: true)]), .cleanup([row(5)]))

        let impossible = PreviewText.cleanup([row(9, permanent: true, skipped: true)])
        XCTAssertEqual(impossible.title, "Ahora no se puede hacer")
        XCTAssertEqual(impossible.action, "Borrar para siempre")
    }

    func testOrganizePreviewTexts() {
        XCTAssertEqual(PreviewText.organize(["Audio", "Audio", "Datos"], mode: .files).title, "3 archivos irán a 2 carpetas")
        XCTAssertEqual(PreviewText.organize(["Audio"], mode: .files).title, "1 archivo irá a 1 carpeta")
        XCTAssertEqual(PreviewText.organize(["Rust", "Go"], mode: .projects).title, "2 proyectos irán a 2 carpetas")
        XCTAssertEqual(PreviewText.organize([], mode: .files).title, "Ahora no se puede hacer")
    }

    func testReportTexts() {
        let trashed = Int64(5_000_000), freed = Int64(9_000_000), failure = CleanupReport.Failure(name: "a", message: "b")
        XCTAssertEqual(CleanupReport(trashedBytes: trashed).title, "\(trashed.asSize) en la papelera")
        XCTAssertNotNil(CleanupReport(trashedBytes: trashed).line)
        XCTAssertEqual(CleanupReport(freedBytes: freed, failures: [failure]).title, "\(freed.asSize) borrados")
        XCTAssertNil(CleanupReport(freedBytes: freed).line)
        XCTAssertEqual(CleanupReport(trashedBytes: trashed, freedBytes: freed).title, "\(trashed.asSize) en la papelera y \(freed.asSize) borrados")
        XCTAssertEqual(CleanupReport(failures: [failure]).title, "No se ha podido limpiar")
    }

    func testPortionOnlyRepeatsUnitWhenItChanges() {
        XCTAssertEqual(portion("6.14 GB", of: "8 GB"), "6.14 de 8 GB")
        XCTAssertEqual(portion("900 MB", of: "8 GB"), "900 MB de 8 GB")
    }

    /// Cada texto tiene su versión en inglés, con los mismos huecos y en el mismo orden.
    func testEnglishCatalogIsComplete() throws {
        struct Catalog: Decodable {
            struct Entry: Decodable { let localizations: [String: Localization]? }
            struct Localization: Decodable { let stringUnit: Unit }
            struct Unit: Decodable { let value: String }
            let strings: [String: Entry]
        }
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../App/Localizable.xcstrings")
        let strings = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url)).strings
        XCTAssertGreaterThan(strings.count, 200)
        for (key, entry) in strings {
            let english = entry.localizations?["en"]?.stringUnit.value ?? ""
            XCTAssertFalse(english.isEmpty, "Sin inglés: \(key)")
            XCTAssertEqual(english.matches(of: /%(@|lld)/).map(\.output.0), key.matches(of: /%(@|lld)/).map(\.output.0), key)
        }
    }
}
