import Foundation

struct FileOperations: Sendable {
    var trash: @Sendable (URL) throws -> Void
    var delete: @Sendable (URL) throws -> Void
    var deleteSimulator: @Sendable (String) throws -> Void
    var deleteRuntime: @Sendable (String) throws -> Void = { _ in throw BrisaError(String(localized: "Operación no disponible.")) }

    static let live = FileOperations(
        trash: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
        delete: { url in
            do { try FileManager.default.removeItem(at: url) } catch {
                // Go guarda sus módulos en carpetas de solo lectura.
                _ = try? Shell.run("/bin/chmod", ["-R", "-P", "u+rwX", url.path(percentEncoded: false)])
                try FileManager.default.removeItem(at: url)
            }
        },
        deleteSimulator: { try Simulators.delete($0) },
        deleteRuntime: { try Simulators.deleteRuntime($0) })

    /// Simulacro: mismas comprobaciones, ningún cambio en el disco.
    static let dryRun = FileOperations(trash: checkPermission, delete: checkPermission, deleteSimulator: { _ in }, deleteRuntime: { _ in })

    @Sendable private static func checkPermission(_ url: URL) throws {
        guard FileManager.default.isDeletableFile(atPath: url.path(percentEncoded: false)) else {
            throw BrisaError(String(localized: "No tienes permiso para moverlo."))
        }
    }
}

struct CleanupReport: Sendable {
    struct Failure: Hashable, Sendable {
        let name: String
        let message: String
    }
    /// Movido a la papelera: aún ocupa disco hasta vaciarla.
    var trashedBytes: Int64 = 0
    /// Borrado de verdad.
    var freedBytes: Int64 = 0
    var failures: [Failure] = []
}

struct Cleaner: Sendable {
    let policy: SafetyPolicy
    var operations = FileOperations.live
    /// Sin ella no se retiran restos de apps.
    var orphans: Orphans?

    /// `running` se consulta al limpiar, no al analizar: una app puede haberse abierto entretanto.
    func run(_ items: [CleanupItem], running: [RunningApp]) -> CleanupReport {
        var report = CleanupReport()
        for item in items {
            do {
                if let reason = item.blockedReason { throw BrisaError(reason) }
                switch item.target {
                case .simulator(let udid):
                    try operations.deleteSimulator(udid)
                    report.freedBytes += item.bytes
                case .runtime(let id):
                    try operations.deleteRuntime(id)
                    report.freedBytes += item.bytes
                case .file(let url) where item.category == .orphans:
                    guard url.existsWithoutFollowingLinks else { continue }
                    guard orphans?.allows(url, policy: policy) == true else { throw BrisaError(String(localized: "Su app vuelve a estar instalada.")) }
                    try operations.trash(url)
                    report.trashedBytes += item.bytes
                case .file(let url) where item.category == .trash:
                    guard policy.allowsPermanentDelete(url) else { throw BrisaError.notAllowed }
                    guard url.existsWithoutFollowingLinks else { continue }
                    try operations.delete(url)
                    report.freedBytes += item.bytes
                case .file(let url) where item.category == .temporary:
                    guard url.existsWithoutFollowingLinks else { continue }
                    guard policy.allowsTemporary(url) else { throw BrisaError(String(localized: "Se ha vuelto a usar hace poco.")) }
                    try operations.trash(url)
                    report.trashedBytes += item.bytes
                case .file(let url):
                    guard policy.allowsTrash(url) else { throw BrisaError.notAllowed }
                    guard url.existsWithoutFollowingLinks else { continue }
                    if let reason = CleanupScanner.blockedReason(folder: url.lastPathComponent, category: item.category, running: running) {
                        throw BrisaError(reason)
                    }
                    if item.fate == .freed {
                        guard policy.allowsFreeing(url) else { throw BrisaError.notAllowed }
                        try operations.delete(url)
                        report.freedBytes += item.bytes
                    } else {
                        try operations.trash(url)
                        report.trashedBytes += item.bytes
                    }
                }
            } catch {
                report.failures.append(.init(name: item.name, message: error.localizedDescription))
            }
        }
        return report
    }
}

struct BrisaError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
    static let notAllowed = BrisaError(String(localized: "Está fuera de las carpetas que Brisa puede limpiar."))
}

extension URL {
    var existsWithoutFollowingLinks: Bool {
        (try? FileManager.default.attributesOfItem(atPath: path(percentEncoded: false))) != nil
    }
}
