import AppKit
import IOKit
import Synchronization

/// Cuántos dedos hay en el trackpad. macOS no lo ofrece a otras apps, así que se usa MultitouchSupport, un framework
/// privado: si algún día cambia, `start` devuelve `false` y el resto de Brisa sigue igual.
@MainActor
final class Trackpad {
    typealias Handler = @Sendable (_ fingers: Int, _ center: CGPoint) -> Void

    private typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Void
    private struct API {
        let list: @convention(c) () -> Unmanaged<CFArray>?
        let register, unregister: @convention(c) (UnsafeMutableRawPointer, Callback) -> Void
        let start: @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
        let stop: @convention(c) (UnsafeMutableRawPointer) -> Int32

        init?() {
            guard let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY),
                  let list = dlsym(library, "MTDeviceCreateList"), let start = dlsym(library, "MTDeviceStart"), let stop = dlsym(library, "MTDeviceStop"),
                  let register = dlsym(library, "MTRegisterContactFrameCallback"),
                  let unregister = dlsym(library, "MTUnregisterContactFrameCallback") else { return nil }
            self.list = unsafeBitCast(list, to: (@convention(c) () -> Unmanaged<CFArray>?).self)
            self.start = unsafeBitCast(start, to: (@convention(c) (UnsafeMutableRawPointer, Int32) -> Int32).self)
            self.stop = unsafeBitCast(stop, to: (@convention(c) (UnsafeMutableRawPointer) -> Int32).self)
            self.register = unsafeBitCast(register, to: (@convention(c) (UnsafeMutableRawPointer, Callback) -> Void).self)
            self.unregister = unsafeBitCast(unregister, to: (@convention(c) (UnsafeMutableRawPointer, Callback) -> Void).self)
        }
    }

    /// La función de aviso es de C y no admite contexto.
    /// El objeto es necesario: al sacar una función suelta de un `Mutex`, Swift la envuelve otra vez en cada lectura,
    /// y tras miles de avisos llamarla desborda la pila.
    nonisolated private static let listener = Mutex<Listener?>(nil)
    private final class Listener: Sendable {
        let handler: Handler
        init(_ handler: @escaping Handler) { self.handler = handler }
    }
    nonisolated private static let lastFingers = Atomic(0)
    nonisolated private static let callback: Callback = { _, touches, count, _, _ in
        let fingers = Int(count)
        // Llegan más de cien avisos por segundo: solo importan los cambios y, con tres dedos, el movimiento.
        guard fingers == 3 || fingers != Trackpad.lastFingers.exchange(fingers, ordering: .relaxed) else { return }
        if fingers == 3 { Trackpad.lastFingers.store(3, ordering: .relaxed) }
        let center = fingers == 3 ? touches.map { Trackpad.center(of: $0, count: fingers) } ?? .zero : .zero
        Trackpad.deliver(fingers: fingers, center: center)
    }

    nonisolated static func deliver(fingers: Int, center: CGPoint) {
        listener.withLock { $0 }?.handler(fingers, center)
    }

    /// Cada dedo ocupa 96 bytes; su posición, de 0 a 1, son dos `Float` en el 32.
    nonisolated static func center(of touches: UnsafeRawPointer, count: Int) -> CGPoint {
        var x: Float = 0, y: Float = 0
        for index in 0..<count {
            x += touches.loadUnaligned(fromByteOffset: index * 96 + 32, as: Float.self)
            y += touches.loadUnaligned(fromByteOffset: index * 96 + 36, as: Float.self)
        }
        return CGPoint(x: Double(x) / Double(count), y: Double(y) / Double(count))
    }

    private var api: API?
    private var devices: CFArray?
    private var wake: (any NSObjectProtocol)?
    private var port: IONotificationPortRef?
    private var iterator: io_iterator_t = 0

    func start(_ handler: @escaping Handler) -> Bool {
        stop()
        guard let api = API() else { return false }
        self.api = api
        Self.listener.withLock { $0 = Listener(handler) }
        connect()
        // Al despertar, el trackpad deja de avisar hasta que se vuelve a pedir.
        wake = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.connect() }
        }
        watchNewDevices()
        return true
    }

    func stop() {
        disconnect()
        Self.listener.withLock { $0 = nil }
        if let wake { NSWorkspace.shared.notificationCenter.removeObserver(wake) }
        wake = nil
        if iterator != 0 { IOObjectRelease(iterator) }
        iterator = 0
        if let port { IONotificationPortDestroy(port) }
        port = nil
        api = nil
    }

    private func connect() {
        disconnect()
        guard let api, let list = api.list()?.takeRetainedValue() else { return }
        devices = list
        for device in Self.pointers(list) {
            api.register(device, Self.callback)
            _ = api.start(device, 0)
        }
    }

    private func disconnect() {
        guard let api, let devices else { return }
        for device in Self.pointers(devices) {
            api.unregister(device, Self.callback)
            _ = api.stop(device)
        }
        self.devices = nil
    }

    private static func pointers(_ list: CFArray) -> [UnsafeMutableRawPointer] {
        (0..<CFArrayGetCount(list)).compactMap { CFArrayGetValueAtIndex(list, $0).map(UnsafeMutableRawPointer.init(mutating:)) }
    }

    /// macOS avisa si se conecta otro trackpad.
    private func watchNewDevices() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("AppleMultitouchDevice"), { info, iterator in
            Trackpad.drain(iterator)
            guard let info else { return }
            let trackpad = Unmanaged<Trackpad>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { trackpad.connect() }
        }, Unmanaged.passUnretained(self).toOpaque(), &iterator)
        // Hay que vaciar los que ya estaban para que avise de los nuevos.
        Self.drain(iterator)
    }

    nonisolated private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }
}
