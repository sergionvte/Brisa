import SwiftUI

/// Las utilidades, en el orden en que se ven en la ventana y en el panel de la barra.
@MainActor enum Utility: String, CaseIterable, Identifiable {
    case awake, scroll, middleClick, gestures, edges, windows, notes, pocket, clipboard, menuBar, keyboard
    nonisolated var id: Self { self }
    /// Las del panel mientras no se elijan otras.
    nonisolated static let usual: [Self] = [.awake, .scroll, .middleClick, .gestures, .edges, .windows, .notes, .keyboard]

    var icon: BrisaIcon {
        switch self {
        case .awake: .coffee
        case .scroll: .scroll
        case .middleClick: .middleClick
        case .gestures: .gestures
        case .edges: .edges
        case .windows: .windows
        case .notes: .notes
        case .pocket: .pocket
        case .clipboard: .clipboard
        case .menuBar: .menuBar
        case .keyboard: .keyboard
        }
    }
    var name: String {
        switch self {
        case .awake: String(localized: "Mantener despierto")
        case .scroll: String(localized: "Invertir el desplazamiento")
        case .middleClick: String(localized: "Clic central")
        case .gestures: String(localized: "Gestos con el ratón")
        case .edges: String(localized: "Bordes del trackpad")
        case .windows: String(localized: "Cambiar de ventana")
        case .notes: String(localized: "Notas en el borde")
        case .pocket: String(localized: "Bolsillo de archivos")
        case .clipboard: String(localized: "Historial del portapapeles")
        case .menuBar: String(localized: "Esconder iconos de la barra")
        case .keyboard: String(localized: "Bloquear el teclado")
        }
    }
    /// El que cabe en el panel y en el menú lateral.
    var shortName: String {
        switch self {
        case .awake: String(localized: "Despierto")
        case .scroll: String(localized: "Invertir")
        case .middleClick: String(localized: "Clic central")
        case .gestures: String(localized: "Gestos")
        case .edges: String(localized: "Bordes")
        case .windows: String(localized: "Ventanas")
        case .notes: String(localized: "Notas")
        case .pocket: String(localized: "Bolsillo")
        case .clipboard: String(localized: "Copiado")
        case .menuBar: String(localized: "Barra")
        case .keyboard: String(localized: "Teclado")
        }
    }

    var isOn: Bool {
        get {
            let all = Utilities.shared
            return switch self {
            case .awake: all.isAwake
            case .scroll: all.reversesWheel
            case .middleClick: all.middleClick
            case .gestures: all.mouseGestures
            case .edges: all.trackpadEdges
            case .windows: all.windowSwitcher
            case .notes: all.edgeNotes
            case .pocket: all.pocket
            case .clipboard: all.clipboard
            case .menuBar: MenuBarIcons.shared.isOn
            case .keyboard: all.isKeyboardLocked
            }
        }
        nonmutating set {
            let all = Utilities.shared
            switch self {
            case .awake: if newValue != all.isAwake { all.toggleAwake() }
            case .scroll: all.reversesWheel = newValue
            case .middleClick: all.middleClick = newValue
            case .gestures: all.mouseGestures = newValue
            case .edges: all.trackpadEdges = newValue
            case .windows: all.windowSwitcher = newValue
            case .notes: all.edgeNotes = newValue
            case .pocket: all.pocket = newValue
            case .clipboard: all.clipboard = newValue
            case .menuBar: MenuBarIcons.shared.turn(newValue)
            case .keyboard: all.lockKeyboard(newValue)
            }
        }
    }

    /// Encendida, pero sin el permiso de macOS que necesita: no hace nada. El teclado, si se ha intentado y no se ha podido.
    var isBlocked: Bool {
        switch self {
        case .keyboard: Utilities.shared.keyboardProblem != nil
        case .clipboard: ClipStore.shared.isDenied
        case .awake, .notes, .pocket, .menuBar: false
        default: isOn && (!Utilities.shared.isTrusted || Utilities.shared.hasFailed)
        }
    }
    /// Dónde se da ese permiso en Ajustes del Sistema.
    var permissionPane: String { self == .clipboard ? "Privacy_Pasteboard" : "Privacy_Accessibility" }
}

/// Las utilidades del panel de la barra de menús, elegidas y ordenadas.
@MainActor @Observable final class ToolsMenu {
    static let shared = ToolsMenu()
    private static let key = "menuTools"
    private var tools = MenuTools(saved: UserDefaults.standard.stringArray(forKey: key), all: Utility.allCases.map(\.rawValue), usual: Utility.usual.map(\.rawValue)) {
        didSet { if tools != oldValue { UserDefaults.standard.set(tools.ids, forKey: Self.key) } }
    }
    var utilities: [Utility] { tools.ids.compactMap(Utility.init) }
    var isFull: Bool { tools.isFull }
    func contains(_ utility: Utility) -> Bool { tools.contains(utility.rawValue) }
    func set(_ utility: Utility, _ isIn: Bool) { tools.set(utility.rawValue, isIn) }
    func move(_ utility: Utility, to index: Int) { tools.move(utility.rawValue, to: index) }
}
