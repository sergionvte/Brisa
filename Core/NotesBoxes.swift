import AppKit

/// Las casillas de verdad de Notas. AppleScript ni las crea ni dice si están marcadas, así que se usa lo mismo que
/// un lector de pantalla: el texto de la nota, su botón «Lista de control» y cada casilla. Funciona con Notas escondida
/// y sin traerla delante. Ante cualquier duda no se pulsa nada.
enum NotesBoxes {
    enum Kind: Equatable, Sendable { case text, open, done, bullet, dash, number }
    struct Line: Equatable, Sendable {
        var text: String
        var kind: Kind
    }

    /// Lo marcado en Notas desde la última vez, puesto en lo que se va a enviar. Al marcar, Notas no cambia la fecha de la nota.
    static func joined(_ wanted: [Line], from old: [Line], to now: [Line]) -> [Line] {
        // Notas añade líneas vacías al final.
        guard now.count >= old.count else { return wanted }
        var result = wanted
        for (old, now) in zip(old, now) where old.kind != now.kind && old.kind != .text && now.kind != .text {
            if let index = result.firstIndex(of: old) { result[index].kind = now.kind }
        }
        return result
    }

    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// La nota que Notas tiene abierta, si su texto es exactamente este.
    static func page(_ lines: [String], waiting seconds: Double = 3) -> Page? {
        guard isAllowed else { return nil }
        let limit = Date.now + seconds
        var elsewhere: [AXUIElement]?
        repeat {
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: NotesApp.bundleID).first
            var windows = app.map { WindowServer.elements(of: $0.processIdentifier) } ?? []
            if windows.isEmpty, let app, app.isFinishedLaunching {
                // Está en otro escritorio, o se cerró la ventana y la app siguió abierta.
                if elsewhere == nil {
                    elsewhere = WindowServer.elementsElsewhere(of: app.processIdentifier)
                    if elsewhere!.isEmpty { giveWindow(to: app) }
                }
                windows = elsewhere!
            }
            for window in windows {
                AXUIElementSetMessagingTimeout(window, 2)
                if let area = window.first(where: { $0.role == kAXTextAreaRole }) {
                    let page = Page(window: window, area: area)
                    if page.has(lines) { return page }
                }
            }
            usleep(15_000)
        } while Date.now < limit
        return nil
    }

    /// Como pulsar su icono del Dock, pero sin traerla delante. La orden de esconderse va pegada, para que la ventana no llegue a
    /// verse; se queda abierta y escondida, así que solo pasa la primera vez.
    private static func giveWindow(to app: NSRunningApplication) {
        guard !app.isActive else { return }
        let notes = AXUIElementCreateApplication(app.processIdentifier)
        func isHidden() -> Bool { notes[kAXHiddenAttribute] as? Bool == true }
        // Si ya estaba escondida, la segunda orden no haría nada y la ventana se quedaría a la vista. Sin ventanas, esto no enseña nada.
        if isHidden() {
            AXUIElementSetAttributeValue(notes, kAXHiddenAttribute as CFString, kCFBooleanFalse)
            for _ in 0..<50 where isHidden() { usleep(10_000) }
        }
        let reopen = NSAppleEventDescriptor.appleEvent(withEventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEReopenApplication),
                                                       targetDescriptor: .init(processIdentifier: app.processIdentifier), returnID: -1, transactionID: 0)
        guard (try? reopen.sendEvent(options: [.noReply, .neverInteract], timeout: 1)) != nil else { return }
        AXUIElementSetAttributeValue(notes, kAXHiddenAttribute as CFString, kCFBooleanTrue)
    }

    struct Page {
        fileprivate let window, area: AXUIElement

        fileprivate struct Row { let line: Line, range: NSRange, box: AXUIElement? }

        func has(_ wanted: [String]) -> Bool {
            guard let text = area[kAXValueAttribute] as? String else { return false }
            return Self.key(text.components(separatedBy: "\n")) == Self.key(wanted)
        }
        /// El HTML pone juntas dos fotos que en la nota van en líneas seguidas.
        private static func key(_ lines: [String]) -> String {
            let object = String(NoteText.object)
            var text = trimmed(lines).joined(separator: "\n")
            while text.contains(object + "\n" + object) { text = text.replacing(object + "\n" + object, with: object + object) }
            return text
        }
        /// Notas añade líneas vacías al final y cambia algunos espacios.
        private static func trimmed(_ lines: [String]) -> [String] {
            var lines = lines.map(clean)
            while lines.last?.isEmpty == true { lines.removeLast() }
            return lines
        }
        private static func clean(_ text: String) -> String {
            var text = text.replacing("\u{A0}", with: " ")
            while text.last?.isWhitespace == true { text.removeLast() }
            return text
        }

        var lines: [Line] { rows.map(\.line) }

        /// Lo que tiene la nota que el HTML no cuenta: citas, resaltados, estilos de título de Notas o alineación.
        var freedom: NoteMarkup.Freedom {
            guard let text = area[kAXValueAttribute] as? String, let marked = marked(NSRange(location: 0, length: text.utf16.count)) else { return .textOnly }
            let title = (text as NSString).range(of: "\n").location
            var freedom = NoteMarkup.Freedom.full
            marked.enumerateAttributes(in: NSRange(location: 0, length: marked.length)) { marks, range, _ in
                let style = marks[.init("AXStyleName")] as? String, alignment = marks[.init("AXATextAlignmentValue")] as? Int ?? 0
                let isUsual = marks.keys.allSatisfy { Self.usual.contains($0.rawValue) } && (style.map(Words.shared.body.contains) ?? true) && [0, 4].contains(alignment)
                if !isUsual { freedom = max(freedom, range.location < title ? .title : .textOnly) }
            }
            return freedom
        }
        private static let usual: Set = ["AXFont", "AXForegroundColor", "AXStyleName", "AXATextAlignmentValue", "AXListItemPrefix", "AXListItemIndex", "AXListItemLevel", "AXAttachment", "AXLink",
                                         "AXUnderline", "AXUnderlineColor", "AXStrikethrough", "AXStrikethroughColor", "AXMisspelled", "AXMarkedMisspelled", "AXAutocorrected"]

        /// Cambia solo esos trozos, como si se escribiera en Notas: lo demás ni se toca. `old` es el texto con el que se calcularon.
        func edit(_ edits: [NotePatch.Edit], from old: [String]) -> Bool {
            guard !edits.isEmpty else { return true }
            let ranges = rows.map(\.range)
            guard ranges.count >= old.count else { return false }
            /// Notas puede tener espacios de más al final de una línea.
            func place(_ index: Int) -> Int {
                var start = 0
                for (line, range) in zip(old, ranges) {
                    if index <= start + line.utf16.count { return range.location + min(index - start, range.length) }
                    start += line.utf16.count + 1
                }
                return ranges.last.map(NSMaxRange) ?? 0
            }
            AXUIElementSetAttributeValue(area, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            for edit in edits.reversed() {
                let start = place(edit.start)
                guard select(NSRange(location: start, length: place(edit.start + edit.length) - start)),
                      AXUIElementSetAttributeValue(area, kAXSelectedTextAttribute as CFString, edit.text as CFString) == .success else { return false }
            }
            return true
        }
        func shows(_ lines: [String]) -> Bool { wait { has(lines) } }

        /// De una sola petición: preguntar línea a línea tarda mucho en las notas largas.
        fileprivate var rows: [Row] {
            guard let text = area[kAXValueAttribute] as? String, let marked = marked(NSRange(location: 0, length: text.utf16.count)) else { return [] }
            var start = 0
            return text.components(separatedBy: "\n").map { line in
                let range = NSRange(location: start, length: line.utf16.count)
                start = NSMaxRange(range) + 1
                return row(line, range, in: marked, at: range.location)
            }
        }
        private func row(_ text: String, _ range: NSRange, in marked: NSAttributedString, at index: Int) -> Row {
            // Las líneas vacías lo dicen en su salto de línea.
            let marks = index < marked.length ? marked.attributes(at: index, effectiveRange: nil) : [:]
            let prefix = (marks[.init("AXListItemPrefix")] as? NSAttributedString)?.string
            return Row(line: Line(text: Self.clean(text), kind: Words.shared.kind(prefix)), range: range, box: marks[.init("AXAttachment")].map { $0 as! AXUIElement })
        }
        private func marked(_ range: NSRange) -> NSAttributedString? {
            var range = CFRange(location: range.location, length: range.length), answer: CFTypeRef?
            guard let value = AXValueCreate(.cfRange, &range),
                  AXUIElementCopyParameterizedAttributeValue(area, kAXAttributedStringForRangeParameterizedAttribute as CFString, value, &answer) == .success else { return nil }
            return answer as? NSAttributedString
        }

        private func select(_ range: NSRange) -> Bool {
            var wanted = CFRange(location: range.location, length: range.length)
            guard let value = AXValueCreate(.cfRange, &wanted) else { return false }
            AXUIElementSetAttributeValue(area, kAXSelectedTextRangeAttribute as CFString, value)
            // Pulsar con otra selección cambiaría otras líneas.
            return wait { selected == range }
        }
        private var selected: NSRange? {
            guard let value = area[kAXSelectedTextRangeAttribute] else { return nil }
            var range = CFRange()
            return AXValueGetValue(value as! AXValue, .cfRange, &range) ? NSRange(location: range.location, length: range.length) : nil
        }
        private func wait(_ seconds: Double = 1.5, until isDone: () -> Bool) -> Bool {
            let limit = Date.now + seconds
            while !isDone() {
                guard Date.now < limit else { return false }
                usleep(5_000)
            }
            return true
        }

        /// Convierte en casillas las líneas que lo piden y las marca. Verdadero solo si la nota queda como `wanted`.
        func apply(_ wanted: [Line]) -> Bool {
            AXUIElementSetAttributeValue(area, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            let before = selected
            defer { if let before { _ = select(before) } }

            var index = 0
            while index < wanted.count {
                let now = rows
                guard now.count >= wanted.count else { return false }
                func isMissing(_ index: Int) -> Bool { [.open, .done].contains(wanted[index].kind) && now[index].line.kind == .text }
                guard isMissing(index) else { index += 1; continue }
                var last = index
                while last + 1 < wanted.count, isMissing(last + 1) { last += 1 }
                let start = now[index].range.location
                guard let button = window.first(where: { $0.role == kAXButtonRole && Words.shared.button.contains($0[kAXDescriptionAttribute] as? String ?? "") }),
                      select(NSRange(location: start, length: NSMaxRange(now[last].range) - start)), button.press(),
                      wait(until: { let rows = rows; return rows.count > index && rows[index].line.kind != .text }) else { return false }
                // Sin avanzar más: si la última está vacía, la selección no la alcanza y va en otra vuelta.
                index += 1
            }

            // Por su texto y no por su sitio: Notas puede estar configurada para bajar al final las marcadas.
            var now = rows
            for kind in [Kind.done, .open] {
                for line in Set(wanted.filter { $0.kind == kind }.map(\.text)).map({ Line(text: $0, kind: kind) }) {
                    var missing = wanted.count { $0 == line } - now.count { $0.line == line }
                    while missing > 0 {
                        guard let index = now.firstIndex(where: { $0.line == Line(text: line.text, kind: kind == .done ? .open : .done) }), let box = now[index].box,
                              select(now[index].range), box.press() else { return false }
                        let range = now[index].range
                        if wait(0.5, until: { marked(range).map { row(line.text, range, in: $0, at: 0).line == line } == true && selected == range }) {
                            now[index] = Row(line: line, range: range, box: box)
                        } else {
                            // Se ha movido, o no ha hecho nada.
                            let before = now.count { $0.line == line }
                            now = rows
                            guard now.count(where: { $0.line == line }) > before else { return false }
                        }
                        dismissQuestion()
                        missing -= 1
                    }
                }
            }
            return wait { Self.same(lines, wanted) }
        }

        /// La primera casilla que se marca en Notas hace que pregunte si las ordena: se deja como está.
        private func dismissQuestion() {
            guard let sheet = (window[kAXChildrenAttribute] as? [AXUIElement])?.first(where: { $0.role == kAXSheetRole }) else { return }
            let buttons = (sheet[kAXChildrenAttribute] as? [AXUIElement] ?? []).filter { $0.role == kAXButtonRole }
            if let cancel = sheet[kAXCancelButtonAttribute] { _ = (cancel as! AXUIElement).press() } else if buttons.count == 2 { _ = buttons[1].press() }
        }

        private static func same(_ found: [Line], _ wanted: [Line]) -> Bool {
            func counted(_ lines: [Line]) -> [String: Int] {
                lines.reduce(into: [:]) { if !$1.text.isEmpty || $1.kind != .text { $0["\($1.kind) \(clean($1.text))", default: 0] += 1 } }
            }
            return counted(found) == counted(wanted)
        }
    }

    /// Cómo llama Notas a las casillas en su idioma, que puede no ser el de Brisa. Solo ese: leerlos todos dejaba ocupados 8 MB.
    private struct Words {
        static let shared = Words()
        private var done: Set = ["checklist item, completed"], open: Set = ["checklist item, incomplete"]
        private var bullet: Set = ["bullet"], dash: Set = ["dash"]
        private(set) var button: Set = ["Checklist"], body: Set = ["Body", "Fixed width", "Monostyled"]

        private init() {
            guard let notes = NSWorkspace.shared.urlForApplication(withBundleIdentifier: NotesApp.bundleID).flatMap(Bundle.init) else { return }
            let wanted = CFPreferencesCopyAppValue("AppleLanguages" as CFString, NotesApp.bundleID as CFString) as? [String]
            for language in Bundle.preferredLocalizations(from: notes.localizations, forPreferences: wanted) {
                func word(_ key: String) -> String { notes.localizedString(forKey: key, value: nil, table: nil, localizations: [Locale.Language(identifier: language)]) }
                done.insert(word("checklist item, completed"))
                open.insert(word("checklist item, incomplete"))
                button.insert(word("Checklist"))
                bullet.insert(word("bullet"))
                dash.insert(word("dash"))
                let shared = Bundle(path: "/System/Library/PrivateFrameworks/NotesShared.framework")
                for bundle in [notes, shared].compactMap({ $0 }) {
                    for key in ["Body", "Fixed width", "Monostyled"] { body.insert(bundle.localizedString(forKey: key, value: nil, table: nil, localizations: [Locale.Language(identifier: language)])) }
                }
            }
        }
        func kind(_ prefix: String?) -> Kind {
            guard let prefix else { return .text }
            // Las numeradas dicen su número o su letra.
            return done.contains(prefix) ? .done : open.contains(prefix) ? .open : bullet.contains(prefix) ? .bullet : dash.contains(prefix) ? .dash : .number
        }
    }
}

private extension AXUIElement {
    subscript(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success ? value : nil
    }
    var role: String { self[kAXRoleAttribute] as? String ?? "" }
    func press() -> Bool { AXUIElementPerformAction(self, kAXPressAction as CFString) == .success }

    /// Sin entrar en las listas de notas y carpetas, que pueden tener miles de filas.
    func first(depth: Int = 0, where matches: (AXUIElement) -> Bool) -> AXUIElement? {
        if matches(self) { return self }
        guard depth < 14, ![kAXTableRole, kAXOutlineRole, kAXTextAreaRole].contains(role) else { return nil }
        for child in self[kAXChildrenAttribute] as? [AXUIElement] ?? [] {
            if let found = child.first(depth: depth + 1, where: matches) { return found }
        }
        return nil
    }
}
