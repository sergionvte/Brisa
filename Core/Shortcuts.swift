import AppKit
import Carbon.HIToolbox

/// Los atajos y el desplazamiento que piden los bordes del trackpad. Los atajos llegan a la app que está delante; el desplazamiento, a lo que
/// haya bajo el puntero. Van a la sesión y no al teclado: así macOS no cree que se está escribiendo, y el gesto siguiente puede empezar.
enum Shortcuts {
    typealias Post = (CGEvent) -> Void
    static let post: @Sendable (CGEvent) -> Void = { $0.post(tap: .cgSessionEventTap) }

    /// Para reconocer lo que desplaza la propia Brisa.
    static let mark: Int64 = 0x4272697361

    /// Control y tabulador, que cambia de pestaña en casi todas las apps.
    static func tab(_ steps: Int, post: Post = post) {
        press(CGKeyCode(kVK_Tab), steps > 0 ? .maskControl : [.maskControl, .maskShift], times: abs(steps), post: post)
    }

    /// Positivo rehace y negativo deshace.
    static func undo(_ steps: Int, post: Post = post) {
        press(key(for: "z") ?? CGKeyCode(kVK_ANSI_Z), steps < 0 ? .maskCommand : [.maskCommand, .maskShift], times: abs(steps), post: post)
    }

    /// Por letras a los lados y por líneas hacia arriba y abajo.
    static func cursor(_ steps: Int, byLines: Bool, post: Post = post) {
        let key = byLines ? (steps > 0 ? kVK_UpArrow : kVK_DownArrow) : (steps > 0 ? kVK_RightArrow : kVK_LeftArrow)
        // Lo que macOS pone a las flechas de verdad.
        press(CGKeyCode(key), [.maskNumericPad, .maskSecondaryFn], times: abs(steps), post: post)
    }

    static func paste(post: Post = post) { press(key(for: "v") ?? CGKeyCode(kVK_ANSI_V), .maskCommand, times: 1, post: post) }

    /// En puntos; positivo sube.
    static func scroll(_ points: Int, post: Post = post) {
        guard points != 0, let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(clamping: points), wheel2: 0, wheel3: 0) else { return }
        // Con ⌘, ⌥ o ⌃ pulsadas muchas apps harían zoom.
        event.flags = []
        event.setIntegerValueField(.eventSourceUserData, value: mark)
        post(event)
    }

    /// Los modificadores son solo los de `flags`, aunque haya otros pulsados.
    private static func press(_ key: CGKeyCode, _ flags: CGEventFlags, times: Int, post: Post) {
        for _ in 0..<times {
            for isDown in [true, false] {
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown) else { return }
                event.flags = flags
                post(event)
            }
        }
    }

    /// Dónde está una letra en el teclado actual, con ⌘ pulsada: no todos tienen la Z en el mismo sitio. macOS solo lo dice en el hilo principal.
    static func key(for character: String) -> CGKeyCode? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(), let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return layout.withUnsafeBytes { bytes in
            guard let layout = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            return (0..<128 as Range<UInt16>).first { key in
                var dead: UInt32 = 0, length = 0, text = [UniChar](repeating: 0, count: 4)
                return UCKeyTranslate(layout, key, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                      &dead, text.count, &length, &text) == noErr && String(utf16CodeUnits: text, count: length) == character
            }
        }
    }
}
