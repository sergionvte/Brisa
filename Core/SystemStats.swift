import Darwin
import Foundation

struct MemorySnapshot: Equatable, Sendable {
    enum Pressure: Int, Sendable { case normal = 1, warning = 2, critical = 4 }
    var total: UInt64 = 1
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var swap: UInt64 = 0
    var pressure = Pressure.normal

    /// Igual que "Memoria utilizada" en Monitor de Actividad; la caché de archivos no cuenta.
    var used: UInt64 { min(app + wired + compressed, total) }
    var fraction: Double { Double(used) / Double(total) }
}

struct DiskSnapshot: Equatable, Sendable {
    var total: Int64 = 1
    var free: Int64 = 0
    var fraction: Double { 1 - Double(free) / Double(total) }
}

struct CPUTicks: Equatable, Sendable {
    let busy: UInt64
    let idle: UInt64

    func usage(since old: CPUTicks) -> Double {
        guard busy >= old.busy, idle >= old.idle else { return 0 }
        let total = (busy - old.busy) + (idle - old.idle)
        return total == 0 ? 0 : Double(busy - old.busy) / Double(total)
    }
}

enum SystemStats {
    private static let host = mach_host_self()

    static func memory() -> MemorySnapshot? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = UInt64(getpagesize())
        let anonymous = UInt64(stats.internal_page_count), purgeable = UInt64(stats.purgeable_count)
        return MemorySnapshot(
            total: ProcessInfo.processInfo.physicalMemory,
            app: (anonymous > purgeable ? anonymous - purgeable : 0) * page,
            wired: UInt64(stats.wire_count) * page,
            compressed: UInt64(stats.compressor_page_count) * page,
            swap: sysctl("vm.swapusage", xsw_usage())?.xsu_used ?? 0,
            pressure: sysctl("kern.memorystatus_vm_pressure_level", Int32(1))
                .flatMap { MemorySnapshot.Pressure(rawValue: Int($0)) } ?? .normal)
    }

    static func cpuTicks() -> CPUTicks? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = load.cpu_ticks
        return CPUTicks(busy: UInt64(user) + UInt64(system) + UInt64(nice), idle: UInt64(idle))
    }

    /// El espacio libre es el de Ajustes del Sistema: cuenta también lo que macOS puede borrar solo cuando haga falta.
    /// Tarda unos milisegundos, así que mejor fuera del hilo principal.
    static func disk() -> DiskSnapshot? {
        // URL nueva cada vez: URL guarda en caché sus valores.
        let values = try? URL(filePath: "/System/Volumes/Data").resourceValues(
            forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        guard let total = values?.volumeTotalCapacity, let free = values?.volumeAvailableCapacity, total > 0 else { return nil }
        return DiskSnapshot(total: Int64(total), free: max(Int64(free), values?.volumeAvailableCapacityForImportantUsage ?? 0))
    }

    private static func sysctl<T: BitwiseCopyable>(_ name: String, _ initial: T) -> T? {
        var value = initial
        var size = MemoryLayout<T>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : nil
    }
}
