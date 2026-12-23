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
                            blockedReason: device.state == "Shutdown" ? nil : "El simulador está encendido.")
            }
        }.sorted { $0.bytes > $1.bytes }
    }

    static func list() -> [CleanupItem] {
        guard let data = try? simctl(["list", "devices", "-j"]) else { return [] }
        return (try? parse(data)) ?? []
    }

    static func delete(_ udid: String) throws {
        guard UUID(uuidString: udid) != nil else { throw BrisaError("Identificador de simulador no válido.") }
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
            throw BrisaError("Xcode no está instalado.")
        }
        let result = try Shell.run("/usr/bin/xcrun", ["simctl"] + arguments)
        guard result.status == 0 else { throw BrisaError("Xcode no pudo completar la operación con el simulador.") }
        return result.output
    }
}
