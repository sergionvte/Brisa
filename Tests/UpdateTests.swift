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

    /// Una app mínima, firmada sin identidad, dentro de un .zip como el de las releases.
    private func archive(version: String, in folder: URL) throws -> URL {
        let app = folder.appending(path: "nueva/Brisa.app"), contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents.appending(path: "MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: contents.path + "/MacOS/Brisa")
        let info = ["CFBundleIdentifier": "com.sergionvte.brisa", "CFBundleExecutable": "Brisa", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": version]
        try (info as NSDictionary).write(to: contents.appending(path: "Info.plist"))
        XCTAssertEqual(try Shell.run("/usr/bin/codesign", ["--force", "--sign", "-", app.path]).status, 0)
        let zip = folder.appending(path: "Brisa.zip")
        XCTAssertEqual(try Shell.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, zip.path]).status, 0)
        return zip
    }

    /// Lo que queda instalado tras intentar poner la 2.0.0, y el fallo si lo hubo.
    private func install(_ version: String, requirement: String, damage: Bool = false) async throws -> (content: [String], failure: UpdateInstaller.Failure?) {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), app = folder.appending(path: "Brisa.app")
        try FileManager.default.createDirectory(at: app.appending(path: "vieja"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let zip = try archive(version: version, in: folder)
        if damage { try Data("no es un zip".utf8).write(to: zip) }
        var failure: UpdateInstaller.Failure?
        do { try await UpdateInstaller(download: { _ in zip }, requirement: requirement).install("2.0.0", over: app) } catch let error as UpdateInstaller.Failure { failure = error }
        return (try FileManager.default.contentsOfDirectory(atPath: app.path), failure)
    }

    func testInstallReplacesTheAppOnlyWhenEverythingMatches() async throws {
        let anyone = #"identifier "com.sergionvte.brisa""#
        let good = try await install("2.0.0", requirement: anyone)
        XCTAssertNil(good.failure)
        XCTAssertEqual(good.content, ["Contents"])
        // Firmada por otro, otra versión y un archivo roto: la instalada no se toca.
        for (result, expected) in [(try await install("2.0.0", requirement: UpdateInstaller.signer), UpdateInstaller.Failure.untrusted),
                                   (try await install("1.0.0", requirement: anyone), .wrongVersion),
                                   (try await install("2.0.0", requirement: anyone, damage: true), .unpack)] {
            XCTAssertEqual(result.failure, expected)
            XCTAssertEqual(result.content, ["vieja"])
        }
    }

    func testAnAppChangedAfterSigningIsRejected() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try archive(version: "2.0.0", in: folder)
        let app = folder.appending(path: "nueva/Brisa.app"), installer = UpdateInstaller(download: { $0 }, requirement: #"identifier "com.sergionvte.brisa""#)
        XCTAssertNoThrow(try installer.check(app, is: "2.0.0"))
        try Data("extra".utf8).write(to: app.appending(path: "Contents/extra"))
        XCTAssertThrowsError(try installer.check(app, is: "2.0.0"))
    }
}
