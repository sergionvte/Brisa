import AppKit

/// Vibraciones cortas del trackpad que se está tocando. La función pública de Apple solo vibra si macOS cree que hay un
/// dedo, y en el borde de abajo ignora los que toma por la mano en reposo; por eso se piden al propio trackpad, con
/// MultitouchSupport. Si algún día cambia, se usa la pública.
final class Haptics: @unchecked Sendable {
    private struct API {
        let id: @convention(c) (UnsafeRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
        let create: @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
        let open, close: @convention(c) (CFTypeRef) -> Int32
        let actuate: @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32

        init?() {
            guard let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY),
                  let id = dlsym(library, "MTDeviceGetDeviceID"), let create = dlsym(library, "MTActuatorCreateFromDeviceID"),
                  let open = dlsym(library, "MTActuatorOpen"), let close = dlsym(library, "MTActuatorClose"),
                  let actuate = dlsym(library, "MTActuatorActuate") else { return nil }
            self.id = unsafeBitCast(id, to: (@convention(c) (UnsafeRawPointer, UnsafeMutablePointer<UInt64>) -> Int32).self)
            self.create = unsafeBitCast(create, to: (@convention(c) (UInt64) -> Unmanaged<CFTypeRef>?).self)
            self.open = unsafeBitCast(open, to: (@convention(c) (CFTypeRef) -> Int32).self)
            self.close = unsafeBitCast(close, to: (@convention(c) (CFTypeRef) -> Int32).self)
            self.actuate = unsafeBitCast(actuate, to: (@convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32).self)
        }
    }

    /// De las que trae el trackpad: 3 es suave, 4 media y 6 fuerte.
    private static let strength: Int32 = 4

    private let api = API()
    /// Cada orden tarda unos 4 ms: aparte, para no frenar el gesto.
    private let queue = DispatchQueue(label: "Brisa: vibración", qos: .userInteractive)
    /// Solo lo usa `queue`, y solo existe mientras dura el gesto.
    private var actuator: CFTypeRef?

    deinit { close() }

    /// Se llama desde el aviso del trackpad, que es cuando `device` es válido.
    func step(on device: UnsafeRawPointer?) {
        let id = device.flatMap(deviceID)
        queue.async { [self] in
            if actuator == nil, let id { open(id) }
            guard let api, let actuator, api.actuate(actuator, Self.strength, 0, 0, 0) == 0 else { return Self.fallback() }
        }
    }

    /// Al levantar el dedo no queda nada abierto.
    func end() { queue.async { [self] in close() } }

    private func deviceID(_ device: UnsafeRawPointer) -> UInt64? {
        var id: UInt64 = 0
        return api?.id(device, &id) == 0 ? id : nil
    }

    private func open(_ id: UInt64) {
        guard let api, let new = api.create(id)?.takeRetainedValue(), api.open(new) == 0 else { return }
        actuator = new
    }

    private func close() {
        if let actuator { _ = api?.close(actuator) }
        actuator = nil
    }

    private static func fallback() {
        DispatchQueue.main.async { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
    }
}
