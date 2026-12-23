import Darwin
import Foundation

/// Recuerda a qué app pertenece cada proceso, para que las lecturas seguidas cuesten poco.
actor ProcessTable {
    private struct Known {
        let started: UInt64
        let app: String
    }
    private var known: [pid_t: Known] = [:]

    /// Memoria por app, sumando sus procesos auxiliares. Clave: ruta de la app.
    func memoryByApp() -> [String: UInt64] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var usage: [String: UInt64] = [:]
        var alive: [pid_t: Known] = [:]
        for pid in pids.prefix(Int(max(count, 0))) where pid > 0 {
            // Los procesos de otros usuarios no se pueden medir.
            guard let info = Self.usage(of: pid) else { continue }
            // macOS reutiliza los números de proceso; la hora de inicio los distingue.
            var entry = known[pid].flatMap { $0.started == info.ri_proc_start_abstime ? $0 : nil }
            if entry == nil, let path = Self.path(of: pid) { entry = Known(started: info.ri_proc_start_abstime, app: Self.appPath(of: path) ?? path) }
            guard let entry else { continue }
            alive[pid] = entry
            usage[entry.app, default: 0] += info.ri_phys_footprint
        }
        known = alive
        return usage
    }

    static func appPath(of executable: String) -> String? {
        let parts = executable.split(separator: "/")
        guard let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return "/" + parts[...index].joined(separator: "/")
    }

    /// Incluye la misma cifra de memoria que muestra Monitor de Actividad.
    private static func usage(of pid: pid_t) -> rusage_info_v4? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? info : nil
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
