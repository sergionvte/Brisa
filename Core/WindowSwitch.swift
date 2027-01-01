import AppKit
import Carbon.HIToolbox

/// Atajo para cualquier app: una tecla con ⌘, ⌥ o ⌃. Al cambiar de ventana es la que se mantiene, y Mayúsculas queda libre: va hacia atrás.
struct SwitchShortcut: Equatable, Sendable {
    enum Problem: Equatable { case needsModifier, usesShift, usedByApps, needsTwo, taken }

    var keyCode: UInt16
    var modifiers: NSEvent.ModifierFlags
    /// Lo que escribe la tecla con el teclado que había al elegirla; las que no escriben tienen nombre propio.
    var character = ""

    static let commandTab = SwitchShortcut(keyCode: UInt16(kVK_Tab), modifiers: .command)
    static let holdable: NSEvent.ModifierFlags = [.command, .option, .control]

    init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, character: String = "") {
        (self.keyCode, self.modifiers, self.character) = (keyCode, modifiers.intersection(Self.holdable), character)
    }

    /// El carácter solo es para enseñarlo.
    static func == (one: Self, other: Self) -> Bool { one.keyCode == other.keyCode && one.modifiers == other.modifiers }

    /// Se guarda en tres claves con el mismo principio.
    init?(from defaults: UserDefaults, _ name: String) {
        guard let key = defaults.object(forKey: name + "Key") as? Int else { return nil }
        self.init(keyCode: UInt16(clamping: key), modifiers: .init(rawValue: UInt(clamping: defaults.integer(forKey: name + "Modifiers"))), character: defaults.string(forKey: name + "Character") ?? "")
    }
    static func save(_ shortcut: SwitchShortcut?, in defaults: UserDefaults, _ name: String) {
        defaults.set(shortcut.map { Int($0.keyCode) }, forKey: name + "Key")
        defaults.set(shortcut.map { Int($0.modifiers.rawValue) }, forKey: name + "Modifiers")
        defaults.set(shortcut?.character, forKey: name + "Character")
    }

    /// `isHeld`: la tecla se mantiene mientras se elige, como en Cambiar de ventana.
    static func problem(modifiers: NSEvent.ModifierFlags, character: String = "", isHeld: Bool = true, isTaken: Bool = false) -> Problem? {
        if modifiers.isDisjoint(with: holdable) { return .needsModifier }
        if modifiers.contains(.shift) { return .usesShift }
        // ⌘C, ⌘Q o ⌘W dejarían de funcionar en todas las apps. Las teclas que no escriben (Tab, F5, flechas) sí valen.
        if let letter = character.unicodeScalars.first, letter.value > 0x20, letter.value != 0x7F, !(0xF700...0xF8FF).contains(letter.value) {
            let held = modifiers.intersection(holdable)
            // Además, ⌥ sola escribe signos como @ y ⌃ sola es de Terminal.
            if !isHeld && [.command, .option, .control].contains(held) { return .needsTwo }
            if held == .command { return .usedByApps }
        }
        return isTaken ? .taken : nil
    }

    /// Es el que macOS reserva para cambiar de app.
    var replacesSystem: Bool { keyCode == Self.commandTab.keyCode && modifiers == .command }

    var modifierSymbols: String {
        [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.command, "⌘")].filter { modifiers.contains($0.0) }.map(\.1).joined()
    }
    var keyName: String {
        switch Int(keyCode) {
        case kVK_Tab: "Tab"
        case kVK_Space: String(localized: "Espacio")
        case kVK_Return: "↩"
        case kVK_Delete: "⌫"
        case kVK_ForwardDelete: "⌦"
        case kVK_Escape: "Esc"
        case kVK_LeftArrow: "←"
        case kVK_RightArrow: "→"
        case kVK_UpArrow: "↑"
        case kVK_DownArrow: "↓"
        default: Self.functionKeys[Int(keyCode)] ?? (character.isEmpty ? "\(keyCode)" : character.uppercased())
        }
    }
    var title: String { "\(modifierSymbols) \(keyName)" }

    private static let functionKeys = Dictionary(uniqueKeysWithValues: [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
        kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ].enumerated().map { ($1, "F\($0 + 1)") })

    var carbonModifiers: Int {
        [(NSEvent.ModifierFlags.control, controlKey), (.option, optionKey), (.command, cmdKey)].reduce(0) { modifiers.contains($1.0) ? $0 | $1.1 : $0 }
    }

    /// macOS ya lo usa para otra cosa, según Ajustes del Sistema → Teclado.
    var isTakenBySystem: Bool {
        var list: Unmanaged<CFArray>?
        guard !replacesSystem, CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return keys.contains {
            $0[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && clashes(code: $0[kHISymbolicHotKeyCode as String] as? Int ?? -1, modifiers: $0[kHISymbolicHotKeyModifiers as String] as? Int ?? 0)
        }
    }
    /// También con Mayúsculas, que es la de ir hacia atrás. Las flechas y las de función traen marcas de más, que no cuentan.
    func clashes(code: Int, modifiers: Int) -> Bool { code == Int(keyCode) && modifiers & (controlKey | optionKey | cmdKey) == carbonModifiers }
}

/// El orden de las ventanas: primero la que se usó hace menos.
struct RecentWindows {
    private(set) var history: [CGWindowID] = []

    mutating func used(_ id: CGWindowID) {
        history.removeAll { $0 == id }
        history.insert(id, at: 0)
    }

    /// `visible` va de delante atrás. Entre las que están a la vista manda ese orden, que es exacto; el historial decide
    /// dónde encajan las de otros escritorios y las minimizadas. Olvida las que ya no existen, salvo que la lista esté a medias.
    mutating func order(visible: [CGWindowID], others: [CGWindowID], isPartial: Bool = false) -> [CGWindowID] {
        // Una repetida haría buscar más ventanas de las que hay.
        var seen: Set<CGWindowID> = []
        let visible = visible.filter { seen.insert($0).inserted }, others = others.filter { seen.insert($0).inserted }
        let onScreen = Set(visible), all = seen
        if !isPartial { history.removeAll { !all.contains($0) } }
        let known = Set(history)
        let slots = history + visible.filter { !known.contains($0) } + others.filter { !known.contains($0) }
        var next = visible.makeIterator()
        history = slots.map { onScreen.contains($0) ? next.next() ?? $0 : $0 }
        return history.filter(all.contains)
    }

    /// La lista completa llega con el panel ya a la vista: las que estaban no se mueven y las nuevas van al final.
    static func completed(_ shown: [CGWindowID], with full: [CGWindowID]) -> [CGWindowID] { shown.filter(full.contains) + full.filter { !shown.contains($0) } }
}

/// Qué miniaturas se conservan al cerrar el panel y en qué orden se renuevan al abrirlo.
enum SavedPictures {
    /// Cada una ocupa menos de 1 MB: con muchas ventanas solo se guardan las más recientes.
    static let limit = 16
    /// Cuántas se piden a la vez: con más apenas se gana tiempo.
    static let atOnce = 2

    /// `windows` va de la más reciente a la más antigua.
    static func kept(of windows: [CGWindowID]) -> Set<CGWindowID> { Set(windows.prefix(limit)) }

    /// Primero las que solo enseñan un icono.
    static func loadOrder(_ windows: [CGWindowID], saved: Set<CGWindowID>) -> [CGWindowID] {
        windows.filter { !saved.contains($0) } + windows.filter(saved.contains)
    }
}

/// Reparte las miniaturas en filas, todas con el mismo alto y tan grandes como quepan.
struct SwitcherGrid: Equatable {
    static let spacing = 8.0, padding = 8.0, header = 24.0
    private static let heights = stride(from: 170.0, through: 50, by: -10)

    private(set) var height = 0.0
    private(set) var widths: [Double] = []
    private(set) var rows: [Range<Int>] = []

    /// `shapes` es el ancho entre el alto de cada ventana.
    init(shapes: [Double], width: Double, height available: Double) {
        for height in Self.heights {
            self.height = height
            widths = shapes.map { min(max(height * $0, max(height * 0.8, 110)), height * 2) }
            rows = []
            var start = 0, used = 0.0
            for (index, item) in widths.enumerated() {
                let cell = item + 2 * Self.padding
                if index > start && used + Self.spacing + cell > width {
                    rows.append(start..<index)
                    (start, used) = (index, 0)
                }
                used += (index > start ? Self.spacing : 0) + cell
            }
            if start < widths.count { rows.append(start..<widths.count) }
            let cell = height + Self.header + 2 * Self.padding
            if Double(rows.count) * (cell + Self.spacing) - Self.spacing <= available { break }
        }
    }

    /// La de arriba o abajo que queda más cerca; en la primera y la última fila da la vuelta.
    func vertical(from index: Int, down: Bool) -> Int {
        guard rows.count > 1, let row = rows.firstIndex(where: { $0.contains(index) }) else { return index }
        let target = rows[(row + (down ? 1 : -1) + rows.count) % rows.count], here = center(of: index, in: rows[row])
        return target.min { abs(center(of: $0, in: target) - here) < abs(center(of: $1, in: target) - here) } ?? index
    }

    /// Distancia al centro del panel: las filas van centradas.
    private func center(of index: Int, in row: Range<Int>) -> Double {
        func length(_ range: Range<Int>) -> Double { range.reduce(0) { $0 + widths[$1] + 2 * Self.padding + Self.spacing } }
        return length(row.lowerBound..<index) + (widths[index] + 2 * Self.padding) / 2 - (length(row) - Self.spacing) / 2
    }
}
