import Foundation

struct CleanupScanner: Sendable {
    let policy: SafetyPolicy
    var simulators: @Sendable () -> [CleanupItem] = { Simulators.all() }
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
                let isArchive = root == SafetyPolicy.archivesRoot
                // Aquí muchos programas de terminal guardan también claves de acceso y modelos: ni marcado ni sin papelera.
                let isMixed = root == ".cache"
                items.append(CleanupItem(
                    name: name, detail: isArchive ? String(localized: "Versiones archivadas: sirven para leer los fallos de lo ya publicado") 
                        : isMixed ? String(localized: "~/.cache: puede guardar claves o modelos descargados") : "~/" + root, bytes: bytes, category: category, target: .file(url),
                    blockedReason: Self.blockedReason(folder: name, category: category, running: running),
                    needsThought: isArchive || isMixed))
            }
        }
        for (root, name) in SafetyPolicy.singleFolders {
            let url = home.appending(path: root).appending(path: name)
            let bytes = Self.size(of: url)
            guard bytes >= Self.minimumBytes, policy.allowsTrash(url) else { continue }
            let isReport = name == "CrashReporter"
            items.append(CleanupItem(name: name, detail: isReport ? String(localized: "Informes de fallos") : String(localized: "Caché de npm"), bytes: bytes,
                                     category: isReport ? .logs : .caches, target: .file(url)))
        }
        for root in policy.temporaryRoots {
            for url in Self.children(of: root) where policy.allowsTemporary(url) {
                // Casi todo son carpetas vacías que macOS y las apps tienen reservadas: no dan espacio y no hay por qué tocarlas.
                let bytes = Self.size(of: url)
                guard bytes >= Self.minimumBytes else { continue }
                items.append(CleanupItem(name: url.lastPathComponent, detail: String(localized: "Más de 3 días sin usarse"), bytes: bytes,
                                         category: .temporary, target: .file(url)))
            }
        }
        for url in Self.children(of: home.appending(path: SafetyPolicy.trashRoot)) where url.lastPathComponent != ".DS_Store" {
            items.append(CleanupItem(name: url.lastPathComponent, detail: String(localized: "Papelera"), bytes: Self.size(of: url),
                                     category: .trash, target: .file(url)))
        }
        return (items + simulators() + (orphans?.scan(policy: policy) ?? [])).sorted { $0.bytes > $1.bytes }
    }

    static func blockedReason(folder: String, category: CleanupCategory, running: [RunningApp]) -> String? {
        switch category {
        case .caches, .logs:
            RunningApp.owns(folder: folder, in: running) ? String(localized: "La app está abierta. Ciérrala antes de limpiar.") : nil
        case .xcode:
            running.contains { $0.bundleID == "com.apple.dt.Xcode" } ? String(localized: "Xcode está abierto. Ciérralo antes de limpiar.") : nil
        case .temporary, .simulators, .runtimes, .orphans, .trash: nil
        }
    }

    static func children(of directory: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    }

    /// Espacio ocupado en disco, sin seguir enlaces ni salir a otros discos. Con `fts`, mucho más ligero que `FileManager`.
    /// Si se cancela la tarea, para enseguida y lo que devuelve no sirve.
    static func size(of url: URL) -> Int64 {
        guard let path = strdup(url.path) else { return 0 }
        defer { free(path) }
        var paths: [UnsafeMutablePointer<CChar>?] = [path, nil]
        guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return 0 }
        defer { fts_close(tree) }
        var blocks: Int64 = 0
        while !Task.isCancelled, let entry = fts_read(tree) {
            switch Int32(entry.pointee.fts_info) {
            case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT: blocks += entry.pointee.fts_statp.pointee.st_blocks
            default: break
            }
        }
        return blocks * 512
    }
}
