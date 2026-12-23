import Foundation

struct CleanupScanner: Sendable {
    let policy: SafetyPolicy
    var simulators: @Sendable () -> [CleanupItem] = { Simulators.list() + Simulators.listRuntimes() }
    var orphans: Orphans?

    private static let minimumBytes: Int64 = 100_000

    func scan(running: [RunningApp]) -> [CleanupItem] {
        let home = policy.home
        var items: [CleanupItem] = []

        for root in SafetyPolicy.cleanupRoots {
            let category: CleanupCategory = switch root {
            case "Library/Caches", ".cache": .caches
            case "Library/Logs": .logs
            default: .xcode
            }
            for url in Self.children(of: home.appending(path: root)) where policy.allowsTrash(url) {
                let bytes = Self.size(of: url)
                guard bytes >= Self.minimumBytes else { continue }
                let name = url.lastPathComponent
                let isArchive = root.hasSuffix("Archives")
                items.append(CleanupItem(
                    name: name, detail: isArchive ? "Versiones archivadas: sirven para leer los fallos de lo ya publicado" : "~/" + root, bytes: bytes, category: category, target: .file(url),
                    blockedReason: Self.blockedReason(folder: name, category: category, running: running),
                    needsThought: isArchive))
            }
        }
        for (root, name) in SafetyPolicy.singleFolders {
            let url = home.appending(path: root).appending(path: name)
            let bytes = Self.size(of: url)
            guard bytes >= Self.minimumBytes, policy.allowsTrash(url) else { continue }
            let isReport = name == "CrashReporter"
            items.append(CleanupItem(name: name, detail: isReport ? "Informes de fallos" : "Caché de npm", bytes: bytes,
                                     category: isReport ? .logs : .caches, target: .file(url)))
        }
        for root in policy.temporaryRoots {
            for url in Self.children(of: root) where policy.allowsTemporary(url) {
                items.append(CleanupItem(name: url.lastPathComponent, detail: "Más de 3 días sin usarse", bytes: Self.size(of: url),
                                         category: .temporary, target: .file(url)))
            }
        }
        for url in Self.children(of: home.appending(path: SafetyPolicy.trashRoot)) where url.lastPathComponent != ".DS_Store" {
            items.append(CleanupItem(name: url.lastPathComponent, detail: "Papelera", bytes: Self.size(of: url),
                                     category: .trash, target: .file(url)))
        }
        return (items + simulators() + (orphans?.scan(policy: policy) ?? [])).sorted { $0.bytes > $1.bytes }
    }

    static func blockedReason(folder: String, category: CleanupCategory, running: [RunningApp]) -> String? {
        switch category {
        case .caches, .logs:
            RunningApp.owns(folder: folder, in: running) ? "La app está abierta. Ciérrala antes de limpiar." : nil
        case .xcode:
            running.contains { $0.bundleID == "com.apple.dt.Xcode" } ? "Xcode está abierto. Ciérralo antes de limpiar." : nil
        case .temporary, .simulators, .runtimes, .orphans, .trash: nil
        }
    }

    static func children(of directory: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    }

    /// Espacio ocupado en disco, sin seguir enlaces.
    static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isDirectoryKey]
        func allocated(_ url: URL) -> Int64 {
            Int64((try? url.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0)
        }
        let isDirectory = (try? url.resourceValues(forKeys: keys))?.isDirectory ?? false
        guard isDirectory, let files = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: Array(keys), errorHandler: { _, _ in true }) else { return allocated(url) }
        var total: Int64 = 0
        while let file = files.nextObject() as? URL {
            autoreleasepool { total += allocated(file) }
        }
        return total
    }
}
