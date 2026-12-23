import Darwin
import Foundation

enum ProcessTable {
    /// Memoria por app, sumando sus procesos auxiliares. Clave: ruta de la app.
    static func memoryByApp() -> [String: UInt64] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var usage: [String: UInt64] = [:]
        for pid in pids.prefix(Int(max(count, 0))) where pid > 0 {
            guard let path = path(of: pid) else { continue }
            usage[appPath(of: path) ?? path, default: 0] += footprint(of: pid)
        }
        return usage
    }

    static func appPath(of executable: String) -> String? {
        let parts = executable.split(separator: "/")
        guard let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return "/" + parts[...index].joined(separator: "/")
    }

    /// La misma cifra que muestra Monitor de Actividad; 0 si el proceso es de otro usuario.
    static func footprint(of pid: pid_t) -> UInt64 {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? info.ri_phys_footprint : 0
    }

    static func isProtected(path: String, bundleID: String, own: String?) -> Bool {
        if bundleID == own { return true }
        let userApps = ["/System/Applications/", "/System/Cryptexes/App/System/Applications/",
                        "/System/Volumes/Preboot/Cryptexes/App/System/Applications/"]
        if userApps.contains(where: path.hasPrefix) { return false }
        return ["/System/", "/usr/", "/sbin/", "/bin/", "/Library/Apple/"].contains(where: path.hasPrefix)
    }

    static func path(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }
}
