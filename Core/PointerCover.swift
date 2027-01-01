import AppKit
import Synchronization

/// Esconde el puntero un instante, mientras un dedo entra desde un borde: sigue moviéndose, pero no se ve ir y volver.
enum PointerCover {
    private static let isHidden = Mutex((now: false, turn: 0))
    /// macOS solo deja esconderlo a la app que está delante, salvo con este permiso, que no está documentado. Sin él no pasa nada: se ve, como siempre.
    private static let isAllowed: Bool = {
        typealias Connection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        guard let connection: Connection = Spaces.symbol("CGSMainConnectionID"), let set: SetProperty = Spaces.symbol("CGSSetConnectionProperty") else { return false }
        return set(connection(), connection(), "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
    }()

    static func set(_ hides: Bool) {
        guard isAllowed else { return }
        let turn: Int? = isHidden.withLock { state in
            guard state.now != hides else { return nil }
            (state.now, state.turn) = (hides, state.turn + 1)
            if hides { CGDisplayHideCursor(CGMainDisplayID()) } else { CGDisplayShowCursor(CGMainDisplayID()) }
            return state.turn
        }
        // Por si el gesto se corta sin avisar, como al dormirse el Mac: nunca más de medio segundo.
        guard hides, let turn else { return }
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 0.5) {
            if isHidden.withLock({ $0.turn == turn }) { set(false) }
        }
    }
}
