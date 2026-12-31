import SwiftUI

/// Las utilidades, en el orden en que se ven en la ventana y en el panel de la barra.
@MainActor enum Utility: String, CaseIterable, Identifiable {
    case awake, scroll, middleClick, gestures, edges, windows, notes, menuBar, keyboard
    nonisolated var id: Self { self }
    /// Las del panel, en dos filas de cuatro. La barra de menús ya tiene su flecha.
    static let quick = allCases.filter { $0 != .menuBar }

    var icon: BrisaIcon {
        switch self {
        case .awake: .coffee
        case .scroll: .scroll
        case .middleClick: .middleClick
        case .gestures: .gestures
        case .edges: .edges
        case .windows: .windows
        case .notes: .notes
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
            case .menuBar: MenuBarIcons.shared.turn(newValue)
            case .keyboard: all.lockKeyboard(newValue)
            }
        }
    }

    /// Encendida, pero sin el permiso de macOS que necesita: no hace nada. El teclado, si se ha intentado y no se ha podido.
    var isBlocked: Bool { self == .keyboard ? Utilities.shared.keyboardProblem != nil : self != .awake && self != .notes && self != .menuBar && isOn && (!Utilities.shared.isTrusted || Utilities.shared.hasFailed) }
}
