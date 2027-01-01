import AppKit
import Carbon.HIToolbox

/// Un atajo que funciona con cualquier app delante. macOS solo avisa de esa combinación: Brisa no ve ninguna otra tecla, y no hace falta permiso.
@MainActor final class GlobalShortcut {
    /// Todos los de Brisa juntos: dos con el mismo número se quitarían las teclas.
    enum Use: UInt32 { case nextWindow = 1, previousWindow, cancelWindow, notes, clips, cancelPick }
    private let number: UInt32
    private let action: () -> Void
    private var current: SwitchShortcut?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(_ use: Use, action: @escaping () -> Void) { (number, self.action) = (use.rawValue, action) }

    /// Nulo lo quita. Falso si macOS no deja usarlo.
    func set(_ new: SwitchShortcut?) -> Bool {
        guard new != current else { return true }
        hotKey.map { _ = UnregisterEventHotKey($0) }
        (hotKey, current) = (nil, nil)
        guard let new else { return true }
        installHandler()
        let id = EventHotKeyID(signature: 0x4252_5341, id: number)
        guard RegisterEventHotKey(UInt32(new.keyCode), UInt32(new.carbonModifiers), id, GetEventDispatcherTarget(), 0, &hotKey) == noErr else { return false }
        current = new
        return true
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Vive tanto como la app: `Utilities` es única y no lo suelta.
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, info in
            var id = EventHotKeyID()
            guard let event, let info, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                                         MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr else { return OSStatus(eventNotHandledErr) }
            let address = UInt(bitPattern: info)
            let pressed = id.id
            return MainActor.assumeIsolated {
                let mine = Unmanaged<GlobalShortcut>.fromOpaque(UnsafeRawPointer(bitPattern: address)!).takeUnretainedValue()
                // El aviso pasa por todos: cada uno atiende el suyo.
                guard mine.number == pressed else { return OSStatus(eventNotHandledErr) }
                mine.action()
                return noErr
            }
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
