import AppKit
import XCTest

final class WindowSwitchTests: XCTestCase {
    func testShortcutsNeedAKeyToHold() {
        XCTAssertEqual(SwitchShortcut.problem(modifiers: []), .needsModifier)
        XCTAssertEqual(SwitchShortcut.problem(modifiers: .shift), .needsModifier)
        XCTAssertEqual(SwitchShortcut.problem(modifiers: [.command, .shift]), .usesShift)
        XCTAssertEqual(SwitchShortcut.problem(modifiers: .option, isTaken: true), .taken)
        XCTAssertNil(SwitchShortcut.problem(modifiers: [.control, .option]))
        // ⌘ sola con algo que escribe dejaría sin copiar o sin salir a todas las apps.
        for key in ["c", "q", "1", ",", "ñ"] { XCTAssertEqual(SwitchShortcut.problem(modifiers: .command, character: key), .usedByApps, key) }
        for key in ["\t", " ", "\u{F708}", "\u{F702}"] { XCTAssertNil(SwitchShortcut.problem(modifiers: .command, character: key)) }
        XCTAssertNil(SwitchShortcut.problem(modifiers: [.command, .option], character: "c"))
        XCTAssertNil(SwitchShortcut.problem(modifiers: .option, character: "\t"))
    }

    /// El de las notas funciona en todas las apps y no se mantiene: con una sola tecla quitaría ⌘C, @ o ⌃C.
    func testShortcutsForAnyAppNeedTwoKeys() {
        for one in [NSEvent.ModifierFlags.command, .option, .control] {
            XCTAssertEqual(SwitchShortcut.problem(modifiers: one, character: "2", isHeld: false), .needsTwo)
            XCTAssertNil(SwitchShortcut.problem(modifiers: one, character: "\u{F708}", isHeld: false))
        }
        XCTAssertNil(SwitchShortcut.problem(modifiers: [.control, .option], character: "n", isHeld: false))
        XCTAssertNil(SwitchShortcut.problem(modifiers: .option, character: " ", isHeld: false))
    }

    func testShortcutsAreRemembered() {
        let name = "brisa.pruebas.\(UUID())", defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertNil(SwitchShortcut(from: defaults, "notes"))
        SwitchShortcut.save(.init(keyCode: 45, modifiers: [.control, .option], character: "n"), in: defaults, "notes")
        XCTAssertEqual(SwitchShortcut(from: defaults, "notes")?.title, "⌃⌥ N")
        XCTAssertNil(SwitchShortcut(from: defaults, "switcher"))
        SwitchShortcut.save(nil, in: defaults, "notes")
        XCTAssertNil(SwitchShortcut(from: defaults, "notes"))
    }

    func testShortcutsOfMacOSCountWithTheirExtraMarks() {
        let left = SwitchShortcut(keyCode: 123, modifiers: .control)
        // Control es 0x1000; las flechas llevan además la marca de tecla de función, y ⇧ es la de ir hacia atrás.
        XCTAssertTrue(left.clashes(code: 123, modifiers: 0x1000 | 0x20000))
        XCTAssertTrue(left.clashes(code: 123, modifiers: 0x1000 | 0x0200))
        XCTAssertFalse(left.clashes(code: 123, modifiers: 0x1000 | 0x0800))
        XCTAssertFalse(left.clashes(code: 124, modifiers: 0x1000))
    }

    /// macOS puede dar la misma en las dos listas, o dos veces en una.
    func testRepeatedWindowsAreShownOnce() {
        var recent = RecentWindows()
        XCTAssertEqual(recent.order(visible: [1, 2, 1], others: [2, 8, 8]), [1, 2, 8])
        recent.used(8)
        XCTAssertEqual(Set(recent.order(visible: [2, 1], others: [1, 8])), [1, 2, 8])
    }

    func testShortcutNames() {
        XCTAssertEqual(SwitchShortcut.commandTab.title, "⌘ Tab")
        XCTAssertEqual(SwitchShortcut(keyCode: 0, modifiers: [.command, .control, .capsLock], character: "a").title, "⌃⌘ A")
        XCTAssertEqual(SwitchShortcut(keyCode: 122, modifiers: .option).title, "⌥ F1")
        XCTAssertEqual(SwitchShortcut(keyCode: 48, modifiers: .command, character: "\t"), .commandTab)
        XCTAssertTrue(SwitchShortcut.commandTab.replacesSystem)
        XCTAssertFalse(SwitchShortcut(keyCode: 48, modifiers: .option).replacesSystem)
        XCTAssertFalse(SwitchShortcut.commandTab.isTakenBySystem)
    }

    func testRecentWindowsGoFirst() {
        var recent = RecentWindows()
        XCTAssertEqual(recent.order(visible: [1, 2], others: [8, 9]), [1, 2, 8, 9])
        // Se salta a otro escritorio y se vuelve: la de allí queda la segunda.
        recent.used(9)
        recent.used(1)
        XCTAssertEqual(recent.order(visible: [1, 2], others: [8, 9]), [1, 9, 2, 8])
        // Un clic cambia el orden de las que se ven sin que nadie avise.
        XCTAssertEqual(recent.order(visible: [2, 1], others: [8, 9]), [2, 9, 1, 8])
        // Se cierran dos y aparece otra.
        XCTAssertEqual(recent.order(visible: [3, 1], others: [8]), [3, 8, 1])
        XCTAssertEqual(recent.history, [3, 8, 1])
    }

    /// Una app tarda en contestar: su ventana minimizada no pierde el sitio.
    func testPartialListForgetsNothing() {
        var recent = RecentWindows()
        for id: CGWindowID in [1, 9, 2] { recent.used(id) }
        XCTAssertEqual(recent.order(visible: [2, 1], others: [], isPartial: true), [2, 1])
        XCTAssertEqual(recent.order(visible: [2, 1], others: [9]), [2, 9, 1])
        XCTAssertEqual(recent.order(visible: [2, 1], others: []), [2, 1])
        XCTAssertEqual(recent.history, [2, 1])
    }

    func testLateWindowsGoLastWithoutMovingTheRest() {
        XCTAssertEqual(RecentWindows.completed([2, 1, 7], with: [2, 9, 1]), [2, 1, 9])
        XCTAssertEqual(RecentWindows.completed([2, 1], with: [2, 1]), [2, 1])
    }

    func testSavedPicturesAreTheMostRecent() {
        XCTAssertEqual(SavedPictures.kept(of: [3, 1, 2]), [1, 2, 3])
        XCTAssertEqual(SavedPictures.kept(of: Array(1...40)), Set(1...16))
    }

    func testWindowsWithoutPictureLoadFirst() {
        XCTAssertEqual(SavedPictures.loadOrder([1, 2, 3, 4], saved: [1, 3, 9]), [2, 4, 1, 3])
        XCTAssertEqual(SavedPictures.loadOrder([1, 2], saved: []), [1, 2])
    }

    func testGridFitsAndKeepsEveryWindow() {
        for count in [1, 2, 7, 30, 80] {
            let shapes = (0..<count).map { [1.6, 0.5, 3, 1][$0 % 4] }, grid = SwitcherGrid(shapes: shapes, width: 1400, height: 800)
            XCTAssertEqual(grid.rows.flatMap { Array($0) }, Array(0..<count))
            XCTAssertLessThanOrEqual(Double(grid.rows.count) * (grid.height + 24 + 16 + 8) - 8, 800, "\(count)")
            for row in grid.rows { XCTAssertLessThanOrEqual(row.reduce(-8.0) { $0 + grid.widths[$1] + 24 }, 1400, "\(count)") }
        }
        XCTAssertEqual(SwitcherGrid(shapes: [1.6, 1.6], width: 1400, height: 800).height, 170)
        XCTAssertTrue(SwitcherGrid(shapes: [], width: 1400, height: 800).rows.isEmpty)
    }

    func testUpAndDownGoToTheNearest() {
        // Tres arriba y dos abajo, centradas.
        let grid = SwitcherGrid(shapes: [1, 1, 1, 1, 1], width: 3 * 186 + 2 * 8, height: 800)
        XCTAssertEqual(grid.rows, [0..<3, 3..<5])
        XCTAssertEqual(grid.vertical(from: 0, down: true), 3)
        XCTAssertEqual(grid.vertical(from: 2, down: true), 4)
        XCTAssertTrue(1...2 ~= grid.vertical(from: 4, down: false))
        XCTAssertEqual(grid.vertical(from: 3, down: true), grid.vertical(from: 3, down: false))
        XCTAssertEqual(SwitcherGrid(shapes: [1, 1], width: 1400, height: 800).vertical(from: 1, down: true), 1)
    }

    /// Con las ventanas que haya abiertas: ninguna repetida ni propia de un proceso sin icono en el Dock.
    func testListsRealWindowsOnce() async {
        let apps = Dictionary(uniqueKeysWithValues: NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map { ($0.processIdentifier, $0.localizedName ?? "") })
        var partial: [Bool] = []
        for await list in WindowServer.windows(of: apps, ownMinimized: []) {
            let all = list.visible + list.others
            XCTAssertEqual(Set(all.map(\.id)).count, all.count)
            XCTAssertTrue(all.allSatisfy { apps[$0.pid] != nil && $0.size.height > 0 })
            partial.append(list.isPartial)
        }
        // Una completa y, como mucho, otra a medias antes.
        XCTAssertTrue([[false], [true, false]].contains(partial), "\(partial)")
    }
}
