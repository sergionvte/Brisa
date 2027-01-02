import AppKit

/// Datos en la biblioteca cuyo nombre es el identificador de una app que ya no está.
/// Si queda cualquier app del mismo fabricante, no se ofrecen: podrían ser suyos.
struct Orphans: Sendable {
    /// Las cachés y registros ya tienen su categoría; las preferencias no ocupan.
    private static let roots = ["Library/Application Support", "Library/Containers", "Library/HTTPStorages", "Library/WebKit",
                                "Library/Saved Application State"]
    private static let minimumBytes: Int64 = 1_000_000

    private let makers: Set<String>
    /// Dónde conoce macOS una app con ese identificador, aunque esté fuera de Aplicaciones.
    private let locations: @Sendable (String) -> [URL]

    init(installed: Set<String>, locations: @escaping @Sendable (String) -> [URL]) {
        makers = Set(installed.compactMap(Self.maker))
        self.locations = locations
    }

    static func live(home: URL) -> Orphans {
        let folders = ["/Applications", "/Applications/Utilities", home.appending(path: "Applications").path].map { URL(filePath: $0) }
        // También un nivel más abajo: "/Applications/Fabricante/App.app".
        let apps = folders.flatMap(CleanupScanner.children).flatMap { $0.pathExtension == "app" ? [$0] : CleanupScanner.children(of: $0) }
        let ids = apps.filter { $0.pathExtension == "app" }.compactMap { Bundle(url: $0)?.bundleIdentifier }
            + NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        return Orphans(installed: Set(ids)) { NSWorkspace.shared.urlsForApplications(withBundleIdentifier: $0) }
    }

    func scan(policy: SafetyPolicy) -> [CleanupItem] {
        Self.roots.flatMap { root in
            CleanupScanner.children(of: policy.home.appending(path: root)).compactMap { url in
                guard allows(url, policy: policy) else { return nil }
                let bytes = CleanupScanner.size(of: url)
                guard bytes >= Self.minimumBytes else { return nil }
                return CleanupItem(name: url.lastPathComponent, detail: String(localized: "~/\(root): no encuentro la app"), bytes: bytes,
                                   category: .orphans, target: .file(url), needsThought: true)
            }
        }
    }

    func allows(_ url: URL, policy: SafetyPolicy) -> Bool {
        let id = url.pathExtension == "savedState" ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
        // Lo barato, primero: casi todo lo que hay es de apps instaladas.
        guard let maker = Self.maker(id), !makers.contains(maker), policy.allowsUninstall(url) else { return false }
        return locations(id).allSatisfy { isLeftover($0, of: maker, home: policy.home) }
    }

    /// Una copia en la papelera o dentro de los propios restos, como un instalador a medias, no es una app instalada.
    private func isLeftover(_ app: URL, of maker: String, home: URL) -> Bool {
        let path = app.standardizedFileURL.path
        if path.hasPrefix(home.appending(path: ".Trash").path + "/") { return true }
        return Self.roots.contains { root in
            let base = home.appending(path: root).standardizedFileURL.path + "/"
            guard path.hasPrefix(base), let folder = path.dropFirst(base.count).split(separator: "/").first else { return false }
            return Self.maker(String(folder)) == maker
        }
    }

    /// "com.vieja.AppBorrada" → "AppBorrada"; "com.spotify.client" → "Spotify". Tal cual si no parece un identificador.
    static func readableName(_ id: String) -> String {
        let id = id.hasSuffix(".savedState") ? String(id.dropLast(11)) : id
        guard maker(id) != nil else { return id }
        let generic: Set = ["app", "client", "desktop", "mac", "macos", "osx", "helper", "agent", "installer", "install"]
        let parts = id.split(separator: "."), name = parts.dropFirst().last { !generic.contains($0.lowercased()) } ?? parts[1]
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// "com.docker.install" → "com.docker". `nil` si no parece un identificador.
    private static func maker(_ id: String) -> String? {
        let parts = id.lowercased().split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, (2...4).contains(parts[0].count), parts.allSatisfy({ !$0.isEmpty && !$0.contains(" ") }) else { return nil }
        return parts[0] + "." + parts[1]
    }
}
