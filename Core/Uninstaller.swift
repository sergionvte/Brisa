import Foundation

struct InstalledApp: Identifiable, Hashable, Sendable {
    let name: String
    let bundleID: String
    let url: URL
    /// Cambia cuando la app se actualiza.
    var updated: Date?
    var bytes: Int64 = 0
    var id: URL { url }

    /// Aprovecha lo ya medido si sigue siendo la misma versión.
    func keepingSize(from known: [InstalledApp]) -> InstalledApp {
        guard let updated, let same = known.first(where: { $0.url == url && $0.updated == updated }) else { return self }
        var copy = self
        copy.bytes = same.bytes
        return copy
    }
}

struct Leftover: Identifiable, Hashable, Sendable {
    let url: URL
    let bytes: Int64
    /// Puede contener documentos o ajustes del usuario: se muestra sin marcar.
    let mayHoldData: Bool
    var id: URL { url }
}

struct Uninstaller: Sendable {
    let home: URL
    var policy: SafetyPolicy { SafetyPolicy(home: home) }

    func installedApps() -> [InstalledApp] {
        [URL(filePath: "/Applications"), home.appending(path: "Applications")]
            .flatMap(CleanupScanner.children)
            .filter { $0.pathExtension == "app" }
            .compactMap { url in
                guard let id = Bundle(url: url)?.bundleIdentifier, !SafetyPolicy.isApple(id) else { return nil }
                let info = url.appending(path: "Contents/Info.plist")
                let updated = try? info.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                return InstalledApp(name: url.deletingPathExtension().lastPathComponent, bundleID: id, url: url, updated: updated)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Restos por identificador exacto; por nombre solo en Application Support.
    func leftovers(of app: InstalledApp, installed: [InstalledApp]) -> [Leftover] {
        let id = app.bundleID
        // Con otra copia instalada, esos archivos siguen en uso.
        guard !id.isEmpty, !installed.contains(where: { $0.bundleID == id && $0.url != app.url }) else { return [] }

        var paths: [(String, Bool)] = [
            ("Library/Caches/\(id)", false), ("Library/Logs/\(id)", false),
            ("Library/Preferences/\(id).plist", false), ("Library/Saved Application State/\(id).savedState", false),
            ("Library/HTTPStorages/\(id)", false), ("Library/WebKit/\(id)", true),
            ("Library/Containers/\(id)", true), ("Library/Application Support/\(id)", true),
        ]
        if !app.name.isEmpty, app.name.caseInsensitiveCompare(id) != .orderedSame {
            paths.append(("Library/Application Support/\(app.name)", true))
        }
        return paths.compactMap { path, mayHoldData in
            let url = home.appending(path: path)
            guard policy.allowsUninstall(url), url.existsWithoutFollowingLinks else { return nil }
            return Leftover(url: url, bytes: CleanupScanner.size(of: url), mayHoldData: mayHoldData)
        }
    }

    /// El simulacro de un resto.
    func canTrash(_ item: Leftover) -> Bool { policy.allowsUninstall(item.url) && (try? FileOperations.dryRun.trash(item.url)) != nil }

    /// Primero la app: si no se puede mover, sus restos se quedan como estaban.
    func uninstall(_ app: InstalledApp, leftovers: [Leftover], trash: (URL) throws -> Void = FileOperations.live.trash) throws -> [String] {
        guard policy.allowsUninstall(app.url) else { throw BrisaError.notAllowed }
        try trash(app.url)
        var failures: [String] = []
        for item in leftovers {
            do {
                guard policy.allowsUninstall(item.url) else { throw BrisaError.notAllowed }
                try trash(item.url)
            } catch { failures.append(item.url.lastPathComponent) }
        }
        return failures
    }
}
