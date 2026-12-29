import Foundation

/// Pregunta a GitHub cuál es la última versión publicada. Junto con `UpdateInstaller`, es la única conexión de Brisa, y solo
/// cuando la persona la pide: no se programa y no envía datos del Mac.
struct UpdateCheck: Sendable {
    enum Result: Equatable, Sendable {
        case current
        case available(String)
    }
    enum Failure: Error { case unexpectedAnswer }

    /// Dirección fija: lo que conteste GitHub nunca decide qué página se abre.
    static let downloadPage = URL(string: "https://github.com/sergionvte/Brisa/releases/latest")!
    private static let endpoint = URL(string: "https://api.github.com/repos/sergionvte/Brisa/releases/latest")!

    var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let live = UpdateCheck { request in
        // Sin cookies ni caché en disco.
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        return try await session.data(for: request)
    }

    func callAsFunction(installed: String) async throws -> Result {
        var request = URLRequest(url: Self.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // Los que pone macOS llevan la versión del sistema y el idioma.
        request.setValue("Brisa", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await fetch(request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let tag = try? JSONDecoder().decode(Release.self, from: data).tag_name,
              let latest = Self.numbers(tag), let current = Self.numbers(installed) else { throw Failure.unexpectedAnswer }
        return current.lexicographicallyPrecedes(latest) ? .available(latest.map(String.init).joined(separator: ".")) : .current
    }

    private struct Release: Decodable { let tag_name: String }

    /// «v1.10.1» → [1, 10, 1]. Nulo si no son tres números.
    static func numbers(_ version: String) -> [Int]? {
        let parts = version.trimmingPrefix("v").split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { part in part.allSatisfy { $0.isASCII && $0.isNumber } ? Int(part) : nil }
        return parts.count == 3 && numbers.count == 3 ? numbers : nil
    }
}
