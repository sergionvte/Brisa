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
        XCTAssertFalse(split.ready.contains { $0.fate != .freed })
    }

    func testAppGroupsPutUnusedFirstAndAlwaysShowTheHeaviest() {
        func app(_ id: Int, idle: Bool = false) -> AppGroups<Int>.Item { .init(id: id, isIdle: idle) }
        // Llegan de más a menos memoria.
        let mixed = [app(1), app(2, idle: true), app(3), app(4), app(5, idle: true), app(6)]
        XCTAssertEqual(AppGroups(mixed, limit: 5).idle, [2, 5])
        XCTAssertEqual(AppGroups(mixed, limit: 5).rest, [1, 3, 4])
        XCTAssertEqual(AppGroups(mixed).idle, [2, 5])
        XCTAssertEqual(AppGroups(mixed).rest, [1, 3, 4, 6])
        let manyIdle = (1...9).map { app($0, idle: $0 != 9) }
        XCTAssertEqual(AppGroups(manyIdle, limit: 5).idle, [1, 2, 3])
        XCTAssertEqual(AppGroups(manyIdle, limit: 5).rest, [9])
        XCTAssertEqual(AppGroups(manyIdle).idle.count, 8)
        XCTAssertEqual(AppGroups(manyIdle.dropLast()).rest, [])
        XCTAssertEqual(AppGroups([app(1), app(2)], limit: 5).rest, [1, 2])
        XCTAssertTrue(AppGroups<Int>([]).isEmpty)
    }

    func testFrozenAppsKeepTheirPlaceAndNewOnesGoLast() {
        var groups = AppGroups([.init(id: 1, isIdle: true), .init(id: 2, isIdle: false), .init(id: 3, isIdle: false)])
        // La 2 se cerró, la 3 ocupa ahora más y la 9 acaba de abrirse.
        groups.append([9, 3, 1])
        XCTAssertEqual(groups.idle, [1])
        XCTAssertEqual(groups.rest, [2, 3, 9])
        groups.append([8, 9])
        XCTAssertEqual(groups.rest, [2, 3, 9, 8])
    }

    func testCleanupPreviewTexts() {
        func row(_ megabytes: Int64, _ fate: CleanupFate = .trashed, skipped: Bool = false) -> PreviewText.Row {
            .init(bytes: megabytes * 1_000_000, fate: fate, isSkipped: skipped)
        }
        let five = Int64(5_000_000).asSize, nine = Int64(9_000_000).asSize, fourteen = Int64(14_000_000).asSize
        let trash = PreviewText.cleanup([row(2), row(3)])
        XCTAssertEqual(trash, .init(title: "\(five) irán a la papelera", line: "Podrás recuperarlo hasta que vacíes la papelera.", action: "Mover a la papelera"))

        let freed = PreviewText.cleanup([row(9, .freed), row(700, .freed, skipped: true)])
        XCTAssertEqual(freed.title, "Vas a liberar \(nine)")
        XCTAssertEqual(freed.action, "Liberar \(nine)")
        XCTAssertFalse(freed.line.contains("Otros"))

        // Lo que va a la papelera no cuenta como espacio liberado.
        let mixed = PreviewText.cleanup([row(5), row(9, .freed)])
        XCTAssertEqual(mixed.title, freed.title)
        XCTAssertTrue(mixed.line.hasSuffix("Otros \(five) irán a la papelera."))

        let lost = PreviewText.cleanup([row(5, .freed), row(9, .lost)])
        XCTAssertEqual(lost, .init(title: "Vas a liberar \(fourteen)", line: "No se podrá recuperar.", action: "Borrar para siempre"))

        // Si lo irreversible se va a saltar, no se anuncia.
        XCTAssertEqual(PreviewText.cleanup([row(5), row(9, .lost, skipped: true)]), .cleanup([row(5)]))

        let impossible = PreviewText.cleanup([row(9, .lost, skipped: true)])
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
        XCTAssertEqual(CleanupReport(freedBytes: freed, failures: [failure]).title, "Has liberado \(freed.asSize)")
        XCTAssertNil(CleanupReport(freedBytes: freed).line)
        XCTAssertEqual(CleanupReport(trashedBytes: trashed, freedBytes: freed).title, "Has liberado \(freed.asSize)")
        XCTAssertEqual(CleanupReport(trashedBytes: trashed, freedBytes: freed).line?.contains(trashed.asSize), true)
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
