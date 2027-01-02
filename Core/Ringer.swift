import AppKit
import AVFoundation
import CoreAudio

/// Uno cada vez: el que avisa o el que se está probando.
@MainActor enum Ringer {
    private static var player: AVAudioPlayer?
    private static var sound: NSSound?
    private static var ending: Task<Void, Never>?
    private static var others: OtherAudio?

    /// Se repite hasta pararlo, y como mucho esos segundos. `isAlarm` es el aviso de verdad: pausa lo demás.
    static func play(_ tone: TimerSound, for seconds: Double, isAlarm: Bool = false) {
        stop()
        guard let url = tone.url else { return }
        if isAlarm { others = OtherAudio() }
        ending = Task {
            let loud = await Task.detached(priority: .userInitiated) { Loudness.wave(of: url) }.value
            guard !Task.isCancelled else { return }
            if let loud, let new = try? AVAudioPlayer(data: loud) {
                new.numberOfLoops = -1
                player = new
                new.play()
            } else {
                // Si una versión futura de macOS los cambia de sitio, suena uno de los de siempre.
                sound = NSSound(named: "Glass")?.copy() as? NSSound
                sound?.loops = true
                sound?.play()
            }
            guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
            stop()
        }
    }
    static func stop() {
        ending?.cancel()
        player?.stop()
        sound?.stop()
        others?.resume()
        (ending, player, sound, others) = (nil, nil, nil, nil)
    }
}

/// Los tonos de macOS están grabados unos 10 dB por debajo de la música de ahora y se perdían con algo sonando. Se suben al prepararlos,
/// sin tocar el volumen del Mac.
enum Loudness {
    /// Cómo de fuerte queda su parte más alta, y lo que nunca se pasa: por encima se rompería el sonido.
    static let target: Float = -7, ceiling: Float = 0.97, mostGain: Float = 20

    /// Media de la parte más alta, en dB, mirando de 0,4 en 0,4 segundos.
    static func level(_ channels: [[Float]], rate: Double) -> Float {
        let count = channels.first?.count ?? 0, size = max(1, Int(rate * 0.4))
        var most: Float = 0
        for start in stride(from: 0, to: count, by: size) {
            let end = min(start + size, count)
            var sum: Float = 0
            for channel in channels { for i in start..<end { sum += channel[i] * channel[i] } }
            most = max(most, sum / Float((end - start) * channels.count))
        }
        return 10 * log10(max(most, 1e-10))
    }

    /// Sube todo por igual y baja solo los picos, un poco antes de que lleguen y soltando despacio, para que no chasquee.
    static func raise(_ channels: [[Float]], rate: Double) -> [[Float]] {
        guard let count = channels.first?.count, count > 0 else { return channels }
        let level = level(channels, rate: rate)
        guard level > -90 else { return channels }
        let gain = pow(10, min(max(target - level, 0), mostGain) / 20), attack = Float(1 / (rate * 0.004)), release = Float(1 / (rate * 0.12))
        var gains = [Float](repeating: 1, count: count), now: Float = 1
        for i in 0..<count {
            let peak = channels.reduce(Float(0)) { max($0, abs($1[i])) } * gain
            now = min(now + release, peak > ceiling ? ceiling / peak : 1)
            gains[i] = now
        }
        for i in (0..<count).reversed() {
            now = min(now + attack, gains[i])
            gains[i] = now
        }
        return channels.map { channel in channel.indices.map { channel[$0] * gain * gains[$0] } }
    }

    /// El tono ya subido, como un archivo de sonido en memoria.
    static func wave(of url: URL) -> Data? {
        guard let file = try? AVAudioFile(forReading: url), let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let data = buffer.floatChannelData, buffer.frameLength > 0 else { return nil }
        let channels = (0..<Int(buffer.format.channelCount)).map { Array(UnsafeBufferPointer(start: data[$0], count: Int(buffer.frameLength))) }
        return wave(raise(channels, rate: buffer.format.sampleRate), rate: Int(buffer.format.sampleRate))
    }
    static func wave(_ channels: [[Float]], rate: Int) -> Data {
        let width = channels.count * 2, size = (channels.first?.count ?? 0) * width
        var wave = Data(capacity: 44 + size)
        func put<Number: FixedWidthInteger>(_ number: Number) { withUnsafeBytes(of: number.littleEndian) { wave.append(contentsOf: $0) } }
        wave.append(contentsOf: "RIFF".utf8); put(UInt32(36 + size)); wave.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(channels.count)); put(UInt32(rate)); put(UInt32(rate * width)); put(UInt16(width)); put(UInt16(16))
        wave.append(contentsOf: "data".utf8); put(UInt32(size))
        for i in 0..<(channels.first?.count ?? 0) { for channel in channels { put(Int16(max(-1, min(1, channel[i])) * 32767)) } }
        return wave
    }
}

/// Pausa la música o el vídeo mientras suena la alarma y luego lo reanuda. Solo si algo está sonando, y solo si de verdad se paró:
/// reanudar lo que ya estaba en pausa sería peor que no hacer nada. Saber qué app suena no pide permisos ni dice qué es.
@MainActor final class OtherAudio {
    private let playing: () -> Set<pid_t>, send: (_ plays: Bool) -> Void
    private var watching: Task<Bool, Never>?

    init(pause: Duration = .milliseconds(400), tries: Int = 25, playing: @escaping () -> Set<pid_t> = OtherAudio.current, send: @escaping (Bool) -> Void = { MediaSeek.play($0) }) {
        (self.playing, self.send) = (playing, send)
        let before = playing()
        guard !before.isEmpty else { return }
        send(false)
        // Algunas apps tardan unos segundos en soltar el sonido.
        watching = Task {
            for _ in 0..<tries {
                try? await Task.sleep(for: pause)
                if !before.isSubset(of: playing()) { return true }
            }
            return false
        }
    }
    /// Si se cierra antes de saberlo, espera a saberlo.
    @discardableResult func resume() -> Task<Void, Never>? {
        guard let watching else { return nil }
        self.watching = nil
        return Task { [send] in if await watching.value { send(true) } }
    }

    nonisolated static func current() -> Set<pid_t> {
        func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress { .init(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain) }
        func number(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32 {
            var place = address(selector), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(object, &place, 0, nil, &size, &value) == noErr ? value : 0
        }
        var place = address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &place, 0, nil, &size) == noErr, size > 0 else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &place, 0, nil, &size, &objects) == noErr else { return [] }
        return Set(objects.filter { number($0, kAudioProcessPropertyIsRunningOutput) != 0 }.map { pid_t(bitPattern: number($0, kAudioProcessPropertyPID)) }).subtracting([getpid(), 0])
    }
}
