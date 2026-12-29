import AppKit
import Carbon.HIToolbox

/// Descarta todo lo que llega del teclado, para limpiarlo. El ratón y el trackpad no pasan por aquí.
/// Ninguna tecla se mira ni se guarda. Si Brisa se cierra, macOS lo retira y el teclado vuelve.
@MainActor final class KeyboardLock {
    /// Teclas de volumen, brillo y reproducción: llegan como eventos del sistema, junto a otros que no son del teclado.
    nonisolated static let systemDefined = CGEventType(rawValue: 14)!
    private static let mediaKeys: Int16 = 8

    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    /// Las que ya estaban pulsadas: se deja pasar que se sueltan, o macOS las creería pulsadas.
    private var held: Set<Int64>
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init(held: Set<Int64> = []) { self.held = held }

    /// `ended` avisa de que el bloqueo termina solo: con la pantalla bloqueada o tras dormir hay que poder escribir la contraseña.
    func start(ended: @escaping @MainActor () -> Void) -> Bool {
        held = Set((0..<128).filter { CGEventSource.keyState(.hidSystemState, key: CGKeyCode($0)) }.map(Int64.init))
        let types = [CGEventType.keyDown, .keyUp, .flagsChanged, Self.systemDefined]
        guard let port = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: types.reduce(0) { $0 | CGEventMask(1) << CGEventMask($1.rawValue) },
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                // El aviso llega por el hilo principal, donde está la fuente.
                let delivers = MainActor.assumeIsolated { Unmanaged<KeyboardLock>.fromOpaque(info).takeUnretainedValue().handle(type, event) }
                return delivers ? Unmanaged.passUnretained(event) : nil
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.port = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        let system = DistributedNotificationCenter.default(), workspace = NSWorkspace.shared.notificationCenter
        observers = [(system, Notification.Name("com.apple.screenIsLocked")), (workspace, NSWorkspace.willSleepNotification), (workspace, NSWorkspace.sessionDidResignActiveNotification)].map { center, name in
            (center, center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated(ended) })
        }
        return true
    }

    func stop() {
        observers.forEach { $0.removeObserver($1) }
        observers = []
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        (port, source) = (nil, nil)
    }

    /// Falso si se descarta.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return true
        case .keyUp, .flagsChanged: return held.remove(event.getIntegerValueField(.keyboardEventKeycode)) != nil
        case .keyDown: return false
        case Self.systemDefined:
            // Las que manda la propia Brisa son de los bordes del trackpad.
            return event.getIntegerValueField(.eventSourceUnixProcessID) == Int64(getpid()) || NSEvent(cgEvent: event)?.subtype.rawValue != Self.mediaKeys
        default: return true
        }
    }

    /// Alguna app protege lo que se escribe, como en un campo de contraseña: macOS le entrega las teclas sin pasar por aquí.
    static var isBypassed: Bool { IsSecureEventInputEnabled() }
}
