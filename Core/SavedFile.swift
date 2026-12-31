import Foundation

/// Un archivo propio de Brisa. Lo que no se puede leer o entender nunca se pisa: antes se aparta con la fecha.
final class SavedFile {
    let url: URL
    /// Dónde ha quedado lo que no se entendía.
    private(set) var copy: URL?
    /// Está, no se puede leer y tampoco apartar.
    private var isBlocked = false

    init(_ url: URL) { self.url = url }

    /// Nulo si no existe o no se entiende. `rescue` salva lo que se pueda de uno dañado.
    func read<Value: Decodable>(_ type: Value.Type, rescue: (Data) -> Value? = { _ in nil }) -> Value? {
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            if (error as NSError).code != NSFileReadNoSuchFileError { setAside() }
            return nil
        }
        if let value = try? JSONDecoder().decode(type, from: data) { return value }
        setAside()
        return rescue(data)
    }

    func write(_ value: some Encodable) throws {
        if isBlocked { setAside() }
        guard !isBlocked else { throw CocoaError(.fileWriteNoPermission) }
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private func setAside() {
        let place = url.deletingPathExtension().appendingPathExtension("\(Int(Date.now.timeIntervalSince1970 * 1000)).json")
        let isMoved = (try? FileManager.default.moveItem(at: url, to: place)) != nil
        if isMoved { copy = place }
        isBlocked = !isMoved && url.existsWithoutFollowingLinks
    }
}
