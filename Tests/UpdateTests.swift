import XCTest

/// Buscar actualizaciones, sin conectarse de verdad.
final class UpdateTests: XCTestCase {
    private func check(_ body: String, status: Int = 200, installed: String = "1.10.1") async throws -> UpdateCheck.Result {
        try await UpdateCheck { request in
            (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }(installed: installed)
    }
    private func assertFails(_ body: String, status: Int = 200, line: UInt = #line) async {
        do { XCTFail("Aceptó la respuesta: \(try await check(body, status: status))", line: line) } catch {}
    }

    func testOnlyANewerVersionCounts() async throws {
        for (tag, expected) in [("v1.10.1", UpdateCheck.Result.current), ("v1.9.9", .current), ("v1.10.0", .current),
                                ("v1.10.2", .available("1.10.2")), ("v1.11.0", .available("1.11.0")), ("2.0.0", .available("2.0.0"))] {
            let result = try await check(#"{"tag_name":"\#(tag)"}"#)
            XCTAssertEqual(result, expected, tag)
        }
        // Por números, no por letras: 1.10 va después de 1.9.
        let result = try await check(#"{"tag_name":"v1.10.0"}"#, installed: "1.9.1")
        XCTAssertEqual(result, .available("1.10.0"))
    }

    func testAnUnexpectedAnswerIsNeverUpToDate() async {
        await assertFails(#"{"message":"rate limit"}"#, status: 403)
        await assertFails(#"{"tag_name":"v1.10.1"}"#, status: 500)
        await assertFails("<html>")
        for tag in ["", "v1.10", "v1.10.1-beta", "v1..2", "v1.-1.2", "última"] { await assertFails(#"{"tag_name":"\#(tag)"}"#) }
    }

    func testTheRequestSaysNothingAboutTheMac() async throws {
        _ = try await UpdateCheck { request in
            XCTAssertEqual(request.url?.absoluteString, "https://api.github.com/repos/sergionvte/Brisa/releases/latest")
            XCTAssertEqual(request.allHTTPHeaderFields, ["Accept": "application/vnd.github+json", "User-Agent": "Brisa", "Accept-Language": "en"])
            XCTAssertNil(request.httpBody)
            return (Data(#"{"tag_name":"v1.0.0"}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }(installed: "1.0.0")
    }
}
