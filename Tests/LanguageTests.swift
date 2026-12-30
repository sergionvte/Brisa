import XCTest

final class LanguageTests: XCTestCase {
    func testReadsWhatMacOSSaves() {
        XCTAssertEqual(Language(saved: nil), .system)
        XCTAssertEqual(Language(saved: []), .system)
        XCTAssertEqual(Language(saved: ["es-MX", "en"]), .es)
        XCTAssertEqual(Language(saved: ["en-GB"]), .en)
        XCTAssertEqual(Language(saved: ["fr"]), .system)
        for language in Language.allCases { XCTAssertEqual(Language(saved: language.saved), language) }
    }

    func testShowsTheChosenLanguageOrTheOneOfTheMac() {
        XCTAssertEqual(Language.en.shown(system: ["es-MX"]), "en")
        XCTAssertEqual(Language.es.shown(system: ["en"]), "es")
        XCTAssertEqual(Language.system.shown(system: ["es-MX", "en"]), "es")
        XCTAssertEqual(Language.system.shown(system: ["en-US"]), "en")
    }
}
