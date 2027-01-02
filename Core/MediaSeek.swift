import AppKit

/// Adelantar o retroceder lo que macOS tenga en «Ahora suena». Solo ofrece a otras apps las teclas de cambiar de canción, así que se usa
/// MediaRemote, un framework privado, que además dice si la app ha hecho caso. Si no, queda pedírselo de otra forma: a Música y Spotify,
/// directamente, con el permiso de Automatización; a YouTube en Safari, con la barra del vídeo.
enum MediaSeek {
    private typealias Descriptor = NSAppleEventDescriptor
    private typealias Send = @convention(c) (Int32, CFDictionary?, AnyObject?, CFString?, UInt32, DispatchQueue, @escaping @convention(block) (UInt32, CFArray?) -> Void) -> Bool
    private static let send: Send? = Spaces.symbol("MRMediaRemoteSendCommandToApp", in: "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote")
    private static let forward: Int32 = 17, backward: Int32 = 18
    private static let players = ["com.apple.Music", "com.spotify.client"]
    private static let bar = VideoBar()
    /// Aparte: espera a que la app conteste y, la primera vez, al permiso.
    private static let queue = DispatchQueue(label: "Brisa: adelantar", qos: .userInitiated)

    static func skip(seconds: Double) {
        guard seconds != 0 else { return }
        queue.async {
            if ask(seconds) { return }
            // No se pregunta a una app cerrada: la abriría.
            for player in players where !NSRunningApplication.runningApplications(withBundleIdentifier: player).isEmpty && move(player, by: seconds) { return }
            _ = bar.move(by: seconds)
        }
    }

    /// Pausar o reanudar lo que haya en «Ahora suena». Pausar lo que ya está en pausa no hace nada.
    static func play(_ plays: Bool) { queue.async { _ = send?(plays ? 0 : 1, nil, nil, nil, 0, .global(qos: .userInitiated)) { _, _ in } } }

    /// Lo contesta la app que suena. Si tarda, se da por hecho: insistir por otro lado movería dos veces.
    private static func ask(_ seconds: Double) -> Bool {
        final class Answer: @unchecked Sendable { var isAccepted = true }
        guard let send else { return false }
        let answer = Answer(), answered = DispatchSemaphore(value: 0)
        let options = ["kMRMediaRemoteOptionSkipInterval": abs(seconds)] as CFDictionary
        // Sin origen ni app: a «Ahora suena».
        let isSent = send(seconds > 0 ? forward : backward, options, nil, nil, 0, .global(qos: .userInitiated)) { error, statuses in
            answer.isAccepted = accepts(error: error, statuses: statuses as? [Int] ?? [])
            answered.signal()
        }
        guard isSent else { return false }
        return answered.wait(timeout: .now() + 0.5) == .timedOut || answer.isAccepted
    }

    /// 0 es que lo ha hecho; cualquier otro número, el motivo por el que no.
    static func accepts(error: UInt32, statuses: [Int]) -> Bool { error == 0 && statuses.contains(0) }

    /// `false` si no es la que suena o no deja.
    private static func move(_ player: String, by seconds: Double) -> Bool {
        guard let state = event("getd", player, "pPlS"), state.typeCodeValue == code("kPSP") || state.enumCodeValue == code("kPSP"),
              let position = event("getd", player, "pPos")?.doubleValue else { return false }
        return event("setd", player, "pPos", to: Descriptor(double: max(position + seconds, 0))) != nil
    }

    private static func code(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }

    /// Leer o cambiar una propiedad de la app. Nulo si falla.
    private static func event(_ verb: String, _ app: String, _ property: String, to value: Descriptor? = nil) -> Descriptor? {
        let record = Descriptor.record()
        for (key, part) in [("want", Descriptor(typeCode: code("prop"))), ("form", Descriptor(enumCode: code("prop"))), ("seld", Descriptor(typeCode: code(property))), ("from", .null())] {
            record.setDescriptor(part, forKeyword: code(key))
        }
        guard let target = record.coerce(toDescriptorType: code("obj ")) else { return nil }
        let event = Descriptor.appleEvent(withEventClass: code("core"), eventID: code(verb), targetDescriptor: Descriptor(bundleIdentifier: app), returnID: -1, transactionID: 0)
        event.setParam(target, forKeyword: code("----"))
        if let value { event.setParam(value, forKeyword: code("data")) }
        guard let reply = try? event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2),
              reply.paramDescriptor(forKeyword: code("errn"))?.int32Value ?? 0 == 0 else { return nil }
        return reply.paramDescriptor(forKeyword: code("----")) ?? reply
    }
}
