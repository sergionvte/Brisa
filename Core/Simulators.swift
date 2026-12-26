import Foundation

enum Simulators {
    private struct Listing: Decodable {
        struct Device: Decodable {
            let udid: String
            let name: String
            let state: String
            let dataPathSize: Int64?
        }
        let devices: [String: [Device]]
    }

    static func parse(_ data: Data) throws -> [CleanupItem] {
        try JSONDecoder().decode(Listing.self, from: data).devices.flatMap { runtime, devices in
            devices.map { device in
                CleanupItem(name: device.name, detail: runtimeName(runtime), bytes: device.dataPathSize ?? 0,
                            category: .simulators, target: .simulator(device.udid),
                            blockedReason: device.state == "Shutdown" ? nil : String(localized: "El simulador está encendido."))
            }
        }.sorted { $0.bytes > $1.bytes }
    }

    /// Simuladores y sistemas descargados, con una sola consulta de cada.
    static func all() -> [CleanupItem] {
        guard let devices = try? simctl(["list", "devices", "-j"]) else { return [] }
        let runtimes = (try? simctl(["runtime", "list", "-j"])).flatMap { try? parseRuntimes($0, devices: devices) }
        return ((try? parse(devices)) ?? []) + (runtimes ?? [])
    }

    // MARK: Sistemas descargados

    private struct Runtime: Decodable {
        let identifier: String
        let runtimeIdentifier: String
        let build: String
        let sizeBytes: Int64?
        let deletable: Bool?
        let lastUsedAt: String?
    }

    static func parseRuntimes(_ data: Data, devices: Data) throws -> [CleanupItem] {
        let devices = try JSONDecoder().decode(Listing.self, from: devices).devices
        return try JSONDecoder().decode([String: Runtime].self, from: data).values.filter { $0.deletable == true }.map { runtime in
            let users = devices[runtime.runtimeIdentifier] ?? []
            let used = runtime.lastUsedAt.flatMap { try? Date($0, strategy: .iso8601) }
                .map { String(localized: "último uso el \($0.formatted(date: .abbreviated, time: .omitted))") } ?? String(localized: "no consta ningún uso")
            let count = users.count == 1 ? String(localized: "1 simulador lo necesita") : String(localized: "\(users.count) simuladores lo necesitan")
            return CleanupItem(name: "\(runtimeName(runtime.runtimeIdentifier)) (\(runtime.build))", detail: "\(count); \(used)",
                               bytes: runtime.sizeBytes ?? 0, category: .runtimes, target: .runtime(runtime.identifier),
                               blockedReason: users.contains { $0.state != "Shutdown" } ? String(localized: "Tiene un simulador encendido.") : nil)
        }.sorted { $0.bytes > $1.bytes }
    }

    private static func currentRuntimes() throws -> [CleanupItem] {
        try parseRuntimes(simctl(["runtime", "list", "-j"]), devices: simctl(["list", "devices", "-j"]))
    }

    static func deleteRuntime(_ id: String) throws {
        guard UUID(uuidString: id) != nil else { throw BrisaError(String(localized: "Identificador no válido.")) }
        guard let current = try currentRuntimes().first(where: { $0.target == .runtime(id) }) else { return }
        if let reason = current.blockedReason { throw BrisaError(reason) }
        _ = try simctl(["runtime", "delete", id])
    }

    static func delete(_ udid: String) throws {
        guard UUID(uuidString: udid) != nil else { throw BrisaError(String(localized: "Identificador de simulador no válido.")) }
        // Se comprueba otra vez: simctl borraría también un simulador encendido.
        let current = try parse(simctl(["list", "devices", "-j"])).first { $0.target == .simulator(udid) }
        guard let current else { return }
        if let reason = current.blockedReason { throw BrisaError(reason) }
        _ = try simctl(["delete", udid])
    }

    /// "…SimRuntime.iOS-27-2" → "iOS 27.2"
    private static func runtimeName(_ identifier: String) -> String {
        let parts = (identifier.split(separator: ".").last ?? "").split(separator: "-")
        guard let system = parts.first else { return identifier }
        let version = parts.dropFirst().prefix { $0.allSatisfy(\.isNumber) }.joined(separator: ".")
        return "\(system) \(version)"
    }

    private static func simctl(_ arguments: [String]) throws -> Data {
        // Sin herramientas de desarrollo, xcrun abriría un instalador.
        guard FileManager.default.fileExists(atPath: "/Applications/Xcode.app") else {
            throw BrisaError(String(localized: "Xcode no está instalado."))
        }
        let result = try Shell.run("/usr/bin/xcrun", ["simctl"] + arguments)
        guard result.status == 0 else { throw BrisaError(String(localized: "Xcode no pudo completar la operación con el simulador.")) }
        return result.output
    }
}
