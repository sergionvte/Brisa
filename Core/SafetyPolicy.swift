import Foundation

/// Lista blanca de lo que Brisa puede retirar: solo hijos directos de carpetas conocidas.
/// La carpeta padre se resuelve, así que un enlace simbólico no puede desviar un borrado.
struct SafetyPolicy: Sendable {
    static let archivesRoot = "Library/Developer/Xcode/Archives"
    static let cleanupRoots = [
        "Library/Caches", "Library/Logs",
        "Library/Developer/Xcode/DerivedData", "Library/Developer/Xcode/iOS DeviceSupport",
        archivesRoot, ".cache",
    ]
    /// Carpetas sueltas dentro de otras que no se pueden limpiar enteras.
    static let singleFolders = [".npm": "_cacache", "Library/Application Support": "CrashReporter"]
    /// Cachés de Apple que sí compensa vaciar.
    private static let allowedApple: Set<String> = ["com.apple.safari"]
    static let liveTemporaryRoots = [URL(filePath: "/private/tmp"), URL(filePath: "/private/var/tmp"), FileManager.default.temporaryDirectory]
    static let leftoverRoots = [
        "Library/Caches", "Library/Logs", "Library/Preferences", "Library/Application Support",
        "Library/Containers", "Library/Saved Application State", "Library/HTTPStorages", "Library/WebKit",
    ]
    static let trashRoot = ".Trash"

    /// Carpetas de macOS que no llevan el prefijo `com.apple.`.
    private static let systemNames: Set<String> = [
        "apple", "cloudkit", "geoservices", "familycircle", "familycircled", "passkit", "gamekit", "animoji",
        "askpermissiond", "addressbook", "coredata", "homekit", "icloud", "clouddocs",
        "knowledge", "mobilesync", "syncservices", "dock", "callhistorydb", "callhistorytransactions",
        "fileprovider", "networkserviceproxy", "crashreporter", "controlcenter", "differentialprivacy",
        "sirientitycache", "trickplay", "tvapp_bag", "lsmimagecache", "sharedimagecache", "photossearch.aapbz",
        "privacypreservingmeasurement", "baseband", "features_config", "menkaure.enabled", "installation",
    ]

    let home: URL
    var temporaryRoots = Self.liveTemporaryRoots
    var now: @Sendable () -> Date = { .now }

    func allowsTrash(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        if Self.singleFolders.contains(where: { $0.value == name && isDirectChild(url, of: home, $0.key) }) { return true }
        guard !Self.isApple(name) || Self.allowedApple.contains(name.lowercased()) else { return false }
        return Self.cleanupRoots.contains { isDirectChild(url, of: home, $0) }
    }

    /// Lo que se borra sin pasar por la papelera: nunca las versiones archivadas de Xcode, que no se pueden volver a crear.
    func allowsFreeing(_ url: URL) -> Bool {
        allowsTrash(url) && !isDirectChild(url, of: home, Self.archivesRoot)
    }

    /// Solo temporales tuyos que llevan días sin tocarse.
    func allowsTemporary(_ url: URL) -> Bool {
        // La fecha, antes que la carpeta: descarta casi todo y cuesta mucho menos.
        !Self.isApple(url.lastPathComponent)
            && isStale(url)
            && temporaryRoots.contains { isDirectChild(url, of: $0, "") }
    }

    /// Nada dentro se ha modificado ni ha llegado en 3 días y todo son archivos o carpetas del usuario.
    private func isStale(_ url: URL, days: Double = 3) -> Bool {
        let limit = Int(now().timeIntervalSince1970 - days * 86_400), owner = getuid()
        // Con `fts`, como al medir: cada archivo se mira una sola vez y se para en el primero reciente.
        guard let path = strdup(url.path(percentEncoded: false)) else { return false }
        defer { free(path) }
        var paths: [UnsafeMutablePointer<CChar>?] = [path, nil]
        guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR, nil) else { return false }
        defer { fts_close(tree) }
        while let entry = fts_read(tree) {
            switch Int32(entry.pointee.fts_info) {
            case FTS_DP: continue
            case FTS_D, FTS_DNR, FTS_F, FTS_SL, FTS_SLNONE:
                let info = entry.pointee.fts_statp.pointee
                // Lo copiado hoy conserva su fecha de siempre, pero no la de cambio.
                guard info.st_uid == owner, max(info.st_mtimespec.tv_sec, info.st_ctimespec.tv_sec) < limit else { return false }
            default: return false
            }
        }
        return true
    }

    func allowsPermanentDelete(_ url: URL) -> Bool {
        isDirectChild(url, of: home, Self.trashRoot)
    }

    func allowsUninstall(_ url: URL) -> Bool {
        guard !Self.isApple(url.lastPathComponent) else { return false }
        if isDirectChild(url, of: URL(filePath: "/"), "Applications") || isDirectChild(url, of: home, "Applications") {
            return url.pathExtension == "app"
        }
        return Self.leftoverRoots.contains { isDirectChild(url, of: home, $0) }
    }

    static func isApple(_ name: String) -> Bool {
        let name = name.lowercased()
        return name.hasPrefix("com.apple.") || name.hasPrefix("group.com.apple.") || systemNames.contains(name)
    }

    private func isDirectChild(_ url: URL, of base: URL, _ root: String) -> Bool {
        let base = base.resolvingSymlinksInPath()
        let expected = root.isEmpty ? base : base.appending(path: root).standardizedFileURL
        let parent = url.standardizedFileURL.deletingLastPathComponent().resolvingSymlinksInPath()
        return parent.pathComponents == expected.pathComponents
    }
}
