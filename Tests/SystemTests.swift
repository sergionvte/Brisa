import XCTest

final class SystemTests: XCTestCase {
    func testLiveReadingsAreCoherent() throws {
        let memory = try XCTUnwrap(SystemStats.memory())
        XCTAssertEqual(memory.total, ProcessInfo.processInfo.physicalMemory)
        XCTAssertGreaterThan(memory.used, 0)
        XCTAssertLessThan(memory.used, memory.total)
        let disk = try XCTUnwrap(SystemStats.disk())
        XCTAssertGreaterThan(disk.free, 0)
        XCTAssertLessThan(disk.free, disk.total)
        // La misma cifra que Ajustes del Sistema, con margen por si algo escribe entre medias.
        let shown = try XCTUnwrap(URL(filePath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage)
        XCTAssertEqual(Double(disk.free), Double(shown), accuracy: 500_000_000)
    }

    func testCPUUsageComesFromTheDifference() {
        let a = CPUTicks(busy: 100, idle: 100), b = CPUTicks(busy: 130, idle: 170)
        XCTAssertEqual(b.usage(since: a), 0.3, accuracy: 0.001)
        XCTAssertEqual(a.usage(since: a), 0)
        XCTAssertEqual(CPUTicks(busy: 5, idle: 5).usage(since: a), 0, "contador reiniciado")
    }

    func testHelpersBelongToTheOutermostApp() {
        XCTAssertEqual(ProcessTable.appPath(of: "/Applications/Claude.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper"), "/Applications/Claude.app")
        XCTAssertNil(ProcessTable.appPath(of: "/usr/bin/swift"))
    }

    func testMemoryByAppIsStableBetweenReadings() async throws {
        let table = ProcessTable(), own = try XCTUnwrap(ProcessTable.path(of: getpid()))
        let key = ProcessTable.appPath(of: own) ?? own
        let first = await table.memoryByApp(), second = await table.memoryByApp()
        XCTAssertGreaterThan(first[key] ?? 0, 0)
        XCTAssertGreaterThan(second[key] ?? 0, 0, "la segunda lectura usa lo recordado")
    }

    func testSystemProcessesAreProtected() {
        func protected(_ path: String, _ id: String) -> Bool { ProcessTable.isProtected(path: path, bundleID: id, own: "com.sergionvte.brisa") }
        XCTAssertTrue(protected("/System/Library/CoreServices/Finder.app", "com.apple.finder"))
        XCTAssertTrue(protected("/Applications/Brisa.app", "com.sergionvte.brisa"))
        XCTAssertTrue(protected("/usr/libexec/x", ""))
        XCTAssertFalse(protected("/System/Applications/Mail.app", "com.apple.mail"))
        XCTAssertFalse(protected("/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app", "com.apple.Safari"))
        XCTAssertFalse(protected("/Applications/WhatsApp.app", "net.whatsapp.WhatsApp"))
    }

    func testTreemapFillsTheAreaProportionallyWithoutOverlap() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 200)
        let values: [Double] = [6, 6, 4, 3, 2, 2, 1]
        let rects = Treemap.layout(values, in: bounds)
        XCTAssertEqual(rects.count, values.count)
        for (value, rect) in zip(values, rects) {
            XCTAssertEqual(rect.width * rect.height, value / 24 * 80_000, accuracy: 0.5)
            XCTAssertTrue(bounds.insetBy(dx: -0.01, dy: -0.01).contains(rect))
        }
        for i in rects.indices { for j in rects.indices where j > i {
            let overlap = rects[i].intersection(rects[j])
            XCTAssertTrue(overlap.isNull || overlap.width * overlap.height < 0.01)
        } }
        XCTAssertEqual(Treemap.layout([], in: bounds), [])
        XCTAssertEqual(Treemap.layout([0, 0], in: bounds), [.zero, .zero])
    }
}
