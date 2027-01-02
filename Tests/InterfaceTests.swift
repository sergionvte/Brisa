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

    func testPlanCountsOnlyWhatFreesSpaceNow() throws {
        XCTAssertNil(CleanupPlan(items: []))
        let freed = try XCTUnwrap(CleanupPlan(items: [item("a", 9_000_000)]))
        XCTAssertNil(freed.title)
        XCTAssertEqual(freed.freed, 9_000_000)
        XCTAssertEqual(freed.action, "Borrar \(Int64(9_000_000).asSize)")
        // Las cachés vuelven a crearse, pero lo borrado no se recupera: hay que decirlo.
        XCTAssertEqual(freed.lines, [.init(label: "No se puede recuperar", bytes: 9_000_000)])
        XCTAssertTrue(freed.risks.isEmpty)

        // Lo que va a la papelera sigue ocupando.
        let trash = try XCTUnwrap(CleanupPlan(items: [item("t", 5_000_000, .temporary)]))
        XCTAssertEqual((trash.freed, trash.trashed).0, 0)
        XCTAssertEqual(trash.title, "\(Int64(5_000_000).asSize) irán a la papelera")
        XCTAssertEqual(trash.action, "Mover a la papelera")
        let mixed = try XCTUnwrap(CleanupPlan(items: [item("a", 9_000_000), item("t", 5_000_000, .temporary)]))
        XCTAssertEqual(mixed.action, freed.action)
        XCTAssertEqual(mixed.freed, 9_000_000)
        XCTAssertEqual(mixed.trashed, 5_000_000)
        XCTAssertEqual(mixed.lines.map(\.bytes), [9_000_000, 5_000_000])
    }

    /// Lo que la pantalla promete recuperar es justo lo que `Cleaner` manda a la papelera.
    func testOnlyWhatGoesToTheTrashIsRecoverable() {
        XCTAssertEqual(CleanupCategory.allCases.filter { item("x", 1, $0).isRecoverable }, [.temporary, .orphans])
    }

    func testPlanNamesWhatIsLostAndAsksToAcceptIt() throws {
        let all = [item("a", 1), item("poco", 2, .trash), item("mucho", 8, .trash), item("sim", 4, .simulators), item("App", 16, .orphans)]
        let plan = try XCTUnwrap(CleanupPlan(items: all))
        XCTAssertEqual(plan.action, "Borrar para siempre")
        XCTAssertTrue(plan.isDanger)
        XCTAssertEqual(plan.risks.map { $0.rows.map(\.name) }, [["mucho", "sim", "poco"], ["App"]])
        XCTAssertEqual(plan.risks.map(\.bytes), [14, 16])
        XCTAssertEqual(plan.freed, 15)
        XCTAssertTrue(plan.risks[0].promise.contains("3"))
        // Aceptar vale para lo que se leyó: con otro elemento, el riesgo es otro.
        let more = try XCTUnwrap(CleanupPlan(items: all + [item("otro", 2, .trash)]))
        XCTAssertNotEqual(more.risks[0], plan.risks[0])
        XCTAssertEqual(more.risks[1], plan.risks[1])
        // Marcar algo sin riesgo no obliga a aceptar de nuevo.
        XCTAssertEqual(CleanupPlan(items: all + [item("z", 32)])?.risks, plan.risks)
    }

    func testProjectPlanNamesUnsavedHistory() throws {
        let web = DevFolder(url: URL(filePath: "/d/web/node_modules"), group: "JavaScript", note: "", bytes: 8)
        var git = DevFolder(url: URL(filePath: "/d/tienda/.git"), group: DevFolders.gitGroup, note: "", bytes: 2)
        let safe = try XCTUnwrap(CleanupPlan(folders: [web], name: \.url.path))
        XCTAssertTrue(safe.risks.isEmpty)
        XCTAssertEqual((safe.freed, safe.trashed).1, 8)
        git.git = GitState(changes: 3, unpushed: 2)
        let plan = try XCTUnwrap(CleanupPlan(folders: [web, git], name: \.url.path))
        XCTAssertEqual(plan.freed, 0)
        XCTAssertEqual(plan.lines.map(\.bytes), [8])
        XCTAssertTrue(plan.isDanger)
        XCTAssertTrue(plan.risks[0].promise.contains("tienda"))
        XCTAssertEqual(plan.risks[0].rows.first?.detail, "3 archivos con cambios, 2 commits sin subir")
        XCTAssertEqual(GitState(stashes: 1).summary, "1 cambio guardado (stash)")
        XCTAssertEqual(GitState(isUnknown: true).summary, "Git no responde: no sé si está todo subido")
    }

    func testOrganizeTexts() {
        XCTAssertEqual(organizeTitle(["Audio", "Audio", "Datos"], mode: .files), "3 archivos irán a 2 carpetas")
        XCTAssertEqual(organizeTitle(["Audio"], mode: .files), "1 archivo irá a 1 carpeta")
        XCTAssertEqual(organizeTitle(["Rust", "Go"], mode: .projects), "2 proyectos irán a 2 carpetas")
        XCTAssertEqual(organizeTitle([], mode: .files), "Ahora no se puede hacer")
        XCTAssertEqual(Organizer.Applied().title(.files), "No se pudo ordenar")
        XCTAssertEqual(Organizer.Restored(moved: 2, failures: ["a"]).title, "Han vuelto 2 de 3")
        XCTAssertEqual(Organizer.Restored(moved: 0, failures: ["a"]).title, "No ha podido volver nada")
        XCTAssertEqual(Organizer.Restored(moved: 0, missing: ["a"]).title, "No quedaba nada que devolver")
        XCTAssertEqual(Organizer.Restored(moved: 2).title, "Deshecho")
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

/// El dibujo del trackpad: dónde va cada zona y cómo se recorre con las flechas.
final class TrackpadZoneTests: XCTestCase {
    private let size = CGSize(width: 566, height: 296)

    func testZonesFitWithoutOverlapping() {
        for width in [480.0, 566, 616] {
            let size = CGSize(width: width, height: 296), zones = TrackpadZone.all(inApp: false), frames = zones.map { $0.frame(in: size) }
            XCTAssertEqual(zones.count, 12)
            for (index, frame) in frames.enumerated() {
                XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: -0.01, dy: -0.01).contains(frame), "\(zones[index])")
                XCTAssertGreaterThan(frame.width, 90)
                XCTAssertTrue(frame.insetBy(dx: -0.01, dy: -0.01).contains(zones[index].label(in: size)), "\(zones[index])")
                if let mark = zones[index].mark(in: size) {
                    XCTAssertTrue(frame.insetBy(dx: -0.01, dy: -0.01).contains(mark), "\(zones[index])")
                    XCTAssertTrue(TrackpadZone.pad(in: size).contains(mark), "\(zones[index])")
                }
                for other in frames[(index + 1)...] { XCTAssertFalse(frame.insetBy(dx: 0.01, dy: 0.01).intersects(other), "\(zones[index])") }
            }
        }
        XCTAssertEqual(TrackpadZone.all(inApp: true).count, 8)
    }

    func testArrowsReachEveryZoneAndStopAtTheEdge() {
        for inApp in [false, true] {
            var seen: Set<TrackpadZone> = [.edge(.left)], pending = Array(seen)
            while let zone = pending.popLast() {
                for way in TrackpadZone.Direction.allCases {
                    let next = zone.next(way, in: size, inApp: inApp)
                    if seen.insert(next).inserted { pending.append(next) }
                }
            }
            XCTAssertEqual(seen, Set(TrackpadZone.all(inApp: inApp)))
        }
        XCTAssertEqual(TrackpadZone.corner(.topLeft).next(.left, in: size, inApp: false), .corner(.topLeft))
        XCTAssertEqual(TrackpadZone.corner(.topLeft).next(.right, in: size, inApp: false), .edge(.top))
        XCTAssertEqual(TrackpadZone.corner(.topLeft).next(.down, in: size, inApp: false), .edge(.left))
        XCTAssertEqual(TrackpadZone.edge(.left).next(.right, in: size, inApp: true), .edge(.right))
        XCTAssertEqual(TrackpadZone.edge(.top).next(.down, in: size, inApp: true), .edge(.bottom))
        XCTAssertEqual(TrackpadZone.flick(.left).next(.right, in: size, inApp: false), .flick(.right))
    }
}
