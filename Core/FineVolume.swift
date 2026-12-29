import AudioToolbox

/// Un cuarto de paso de volumen. Con el brillo basta con mandar la tecla con Mayúsculas y ⌥, pero con el volumen macOS no hace caso a otras
/// apps y da el paso entero: se cambia en la salida de sonido, sin el indicador de macOS.
enum FineVolume {
    static let step: Float = 1 / 64
    /// Una salida inalámbrica puede tardar en contestar: aparte, para no frenar el gesto.
    private static let queue = DispatchQueue(label: "Brisa: volumen", qos: .userInteractive)

    /// `failed` si la salida no deja cambiarlo, como algunos monitores.
    static func change(up: Bool, failed: @escaping @Sendable () -> Void) {
        queue.async {
            guard let device = output(), let volume = volume(of: device), set(next(after: volume, up: up), on: device) else { return failed() }
        }
    }

    static func next(after volume: Float, up: Bool) -> Float { min(1, max(0, volume + (up ? step : -step))) }

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func output() -> AudioDeviceID? {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal), device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr && device != 0 ? device : nil
    }
    private static func volume(of device: AudioDeviceID) -> Float? {
        var address = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput), volume = Float(0), size = UInt32(MemoryLayout<Float>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume) == noErr ? volume : nil
    }
    private static func set(_ volume: Float, on device: AudioDeviceID) -> Bool {
        var address = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput), volume = volume, canSet = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(device, &address, &canSet) == noErr && canSet.boolValue
            && AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float>.size), &volume) == noErr
    }
}
