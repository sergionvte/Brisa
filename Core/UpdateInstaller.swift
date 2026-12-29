import Foundation
import Security

/// Descarga una versión, comprueba que la firmó quien publica Brisa y la pone en el sitio de la instalada.
/// Hasta que todo encaja no se toca la app que hay.
struct UpdateInstaller: Sendable {
    enum Failure: Error { case download, unpack, untrusted, wrongVersion }

    /// El certificado «Brisa» con el que firma `Tools/release.sh`. Si cambia, las versiones ya instaladas rechazan las nuevas.
    static let signer = #"identifier "com.sergionvte.brisa" and certificate leaf = H"b71089f28a9143a2bed9dd1df8a41b8231dfe744""#

    /// Devuelve un archivo que ya es de quien llama.
    var download: @Sendable (URL) async throws -> URL
    var requirement = signer

    static let live = UpdateInstaller { url in
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("Brisa", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (file, response) = try await session.download(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            try? FileManager.default.removeItem(at: file)
            throw Failure.download
        }
        return file
    }

    static func archive(of version: String) -> URL {
        URL(string: "https://github.com/sergionvte/Brisa/releases/download/v\(version)/Brisa-\(version).zip")!
    }

    func install(_ version: String, over app: URL) async throws {
        let files = FileManager.default
        let zip = try await download(Self.archive(of: version))
        defer { try? files.removeItem(at: zip) }
        // En el mismo disco que la app: así el cambio es de una vez, sin quedarse a medias.
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: folder) }
        guard try Shell.run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path]).status == 0 else { throw Failure.unpack }
        let new = folder.appending(path: "Brisa.app")
        try check(new, is: version)
        _ = try files.replaceItemAt(app, withItemAt: new)
    }

    /// Una versión antigua también está bien firmada: por eso se mira además que sea la anunciada.
    func check(_ app: URL, is version: String) throws {
        guard try app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else { throw Failure.untrusted }
        var code: SecStaticCode?, rule: SecRequirement?
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(requirement as CFString, [], &rule) == errSecSuccess, let rule,
              SecStaticCodeCheckValidity(code, flags, rule) == errSecSuccess else { throw Failure.untrusted }
        let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
        guard info?["CFBundleShortVersionString"] as? String == version else { throw Failure.wrongVersion }
    }
}
