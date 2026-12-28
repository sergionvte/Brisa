import AppKit
import SwiftUI

extension Note.Tint {
    var color: Color {
        switch self {
        case .amber: .dynamic(0xE59A1F, 0xF2A93B)
        case .blue: .dynamic(0x2F82DE, 0x4C9BEF)
        case .green: .dynamic(0x2E9E63, 0x46B97C)
        case .pink: .dynamic(0xDB5A86, 0xE8749B)
        case .violet: .dynamic(0x7C5CE0, 0x9A84F0)
        }
    }
    var name: String {
        switch self {
        case .amber: String(localized: "Ámbar")
        case .blue: String(localized: "Azul")
        case .green: String(localized: "Verde")
        case .pink: String(localized: "Rosa")
        case .violet: String(localized: "Violeta")
        }
    }
}
extension Note {
    var name: String {
        if !content.title.allSatisfy(\.isWhitespace) { return content.title }
        return content.text.split(separator: "\n").first.map(String.init) ?? String(localized: "Nota nueva")
    }
}

/// Las notas que asoman por el borde derecho de la pantalla. En reposo son unas marcas finas y nada las vigila: es macOS quien
/// avisa cuando llega el puntero.
@MainActor final class EdgeNotes {
    @MainActor @Observable final class Model {
        fileprivate(set) var isRevealed = false
        fileprivate(set) var hovered: Int?
        fileprivate(set) var isPinned = false
    }

    private static let shut = 7.0, wide = 160.0
    let model = Model()
    private let store = NotesStore.shared
    private var tabs: NSPanel?
    private var note: NotePanel?
    private var waiting: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard tabs == nil else { return }
        store.load()
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        // En todos los escritorios, pero no encima de un vídeo a pantalla completa.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, false)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .none)
        let view = EdgeView(rootView: AnyView(EdgeTabs(model: model, store: store, open: { [weak self] in self?.open($0) }, add: { [weak self] in self?.add() }).themed()))
        view.sizingOptions = []
        view.pointer = { [weak self] in self?.pointer($0) }
        panel.contentView = view
        tabs = panel
        place()
        panel.orderFrontRegardless()
        observers = [NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }]
        watchNotes()
    }

    func stop() {
        waiting?.cancel()
        close()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        tabs?.orderOut(nil)
        tabs?.contentView = nil
        tabs = nil
        (model.isRevealed, model.hovered) = (false, nil)
        store.stop()
    }

    /// Cuántas pestañas hay decide el alto del panel.
    private func watchNotes() {
        withObservationTracking { _ = store.book.notes.count } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.tabs != nil else { return }
                self.place()
                self.watchNotes()
            }
        }
    }

    private var screen: NSScreen? { NSScreen.screens.first }

    private func place() {
        guard let tabs, let area = screen?.visibleFrame else { return }
        let resting = EdgeTabs.height(of: max(store.book.onEdge.count, 1)), top = (area.midY + resting / 2).rounded()
        let rows = store.book.onEdge.count + 1 + (store.book.others.isEmpty ? 0 : 1)
        let height = model.isRevealed ? EdgeTabs.height(of: rows) : resting, width = model.isRevealed ? Self.wide : Self.shut
        tabs.setFrame(NSRect(x: area.maxX - width, y: top - height, width: width, height: height), display: true)
    }

    // MARK: Puntero

    /// Distancia desde arriba, o nulo al salir.
    private func pointer(_ y: Double?) {
        let row = y.map { Int($0 / (EdgeTabs.row + EdgeTabs.gap)) }
        if model.hovered != row { model.hovered = row }
        if (y != nil) == model.isRevealed {
            waiting?.cancel()
            waiting = nil
        } else if waiting == nil {
            // Un instante de calma: ir a la barra de desplazamiento de una ventana no debe sacarlas.
            waiting = Task {
                try? await Task.sleep(for: .milliseconds(y == nil ? 300 : 140))
                guard !Task.isCancelled else { return }
                waiting = nil
                reveal(y != nil)
            }
        }
    }

    private func reveal(_ shows: Bool) {
        guard shows != model.isRevealed else { return }
        if shows {
            store.glanced()
            model.isRevealed = true
            place()
        } else {
            model.isRevealed = false
            // El panel encoge cuando las pestañas ya han vuelto al borde.
            Task {
                try? await Task.sleep(for: .milliseconds(220))
                if !model.isRevealed { place() }
            }
        }
    }

    // MARK: Nota

    private func add() { open(store.add()) }

    private func open(_ id: Note.ID) {
        waiting?.cancel()
        waiting = nil
        reveal(false)
        if store.openID == id, note != nil { return close() }
        close()
        guard let area = screen?.visibleFrame else { return }
        store.opened(id)
        let size = NoteView.size, panel = NotePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .utilityWindow)
        panel.isMovableByWindowBackground = true
        panel.leave = { [weak self] in if self?.model.isPinned == false { self?.close() } }
        panel.cancel = { [weak self] in self?.close() }
        panel.contentView = FirstClickView(rootView: AnyView(NoteView(id: id, store: store, model: model, pin: { [weak self] in self?.model.isPinned.toggle() },
                                                                      close: { [weak self] in self?.close() }).themed()))
        panel.setFrame(NSRect(x: area.maxX - size.width - 18, y: (area.midY - size.height / 2).rounded(), width: size.width, height: size.height), display: true)
        note = panel
        panel.makeKeyAndOrderFront(nil)
    }

    private func close() {
        guard let note else { return }
        // Primero se olvida: al ocultarse deja de ser la ventana activa y volvería a pasar por aquí.
        self.note = nil
        model.isPinned = false
        note.makeFirstResponder(nil)
        note.orderOut(nil)
        note.contentView = nil
        store.closed()
        place()
    }

    /// Los botones responden al primer clic aunque la ventana no sea la activa.
    private class FirstClickView: NSHostingView<AnyView> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private final class EdgeView: FirstClickView {
        var pointer: ((Double?) -> Void)?
        /// Sigue sola al tamaño de la vista: basta con ponerla una vez.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, area == nil else { return }
            let new = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
            addTrackingArea(new)
            area = new
        }
        private var area: NSTrackingArea?
        private func report(_ event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            pointer?(isFlipped ? point.y : bounds.height - point.y)
        }
        override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); report(event) }
        override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); report(event) }
        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            // Al cambiar de tamaño macOS también avisa, con el puntero todavía dentro.
            guard let window, !window.frame.contains(NSEvent.mouseLocation) else { return }
            pointer?(nil)
        }
    }

    private final class NotePanel: NSPanel {
        var leave: (() -> Void)?
        var cancel: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func resignKey() {
            super.resignKey()
            leave?()
        }
        override func cancelOperation(_ sender: Any?) { cancel?() }
        /// Con otra app delante, el menú Edición de Brisa no está: los atajos de siempre se atienden aquí.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            let action: Selector? = switch (flags, event.charactersIgnoringModifiers?.lowercased()) {
            case (.command, "x"): #selector(NSText.cut)
            case (.command, "c"): #selector(NSText.copy(_:))
            case (.command, "v"): #selector(NSText.paste)
            case (.command, "a"): #selector(NSText.selectAll)
            case (.command, "z"): Selector(("undo:"))
            case ([.command, .shift], "z"): Selector(("redo:"))
            default: nil
            }
            if let action, NSApp.sendAction(action, to: nil, from: self) { return true }
            if flags == .command, event.charactersIgnoringModifiers == "w" {
                cancel?()
                return true
            }
            return super.performKeyEquivalent(with: event)
        }
    }
}

// MARK: Pestañas

struct EdgeTabs: View {
    static let row = 34.0, gap = 8.0
    static func height(of rows: Int) -> Double { Double(rows) * (row + gap) - gap }

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: EdgeNotes.Model
    let store: NotesStore
    let open: (Note.ID) -> Void
    let add: () -> Void

    var body: some View {
        let notes = store.book.onEdge, others = store.book.others, isOut = model.isRevealed
        VStack(alignment: .trailing, spacing: Self.gap) {
            ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                Button { open(note.id) } label: { tab(note.tint.color, index) { Text(note.name).lineLimit(1) } }.accessibilityLabel(note.name)
            }
            if isOut {
                if !others.isEmpty {
                    Menu { ForEach(others) { note in Button(note.name) { open(note.id) } } } label: { tab(nil, notes.count) { Text("Más…") } }
                        .menuStyle(.button).menuIndicator(.hidden)
                }
                Button(action: add) {
                    tab(nil, notes.count + (others.isEmpty ? 0 : 1)) { Label("Nueva", systemImage: "plus") }
                }
            } else if notes.isEmpty { tab(theme.accent, 0) { EmptyView() }.accessibilityHidden(true) }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isOut)
        .animation(reduceMotion ? nil : .snappy(duration: 0.12), value: model.hovered)
    }

    private func tab(_ color: Color?, _ index: Int, @ViewBuilder label: () -> some View) -> some View {
        let isOut = model.isRevealed, isHovered = isOut && model.hovered == index
        let shape = UnevenRoundedRectangle(topLeadingRadius: isOut ? 11 : 4, bottomLeadingRadius: isOut ? 11 : 4, style: .continuous)
        return HStack(spacing: 0) {
            (color ?? .clear).frame(width: 7)
            if isOut { label().font(.system(size: 13, weight: .semibold)).padding(.leading, color == nil ? 5 : 10).padding(.trailing, 12).frame(width: isHovered ? 147 : 137, alignment: .leading) }
        }
        .frame(height: Self.row).background(isHovered ? theme.chip : theme.card).clipShape(shape).contrastBorder(shape).contentShape(shape)
    }
}

// MARK: Nota

struct NoteView: View {
    static let size = CGSize(width: 340, height: 392)

    @Environment(\.theme) private var theme
    let id: Note.ID
    let store: NotesStore
    let model: EdgeNotes.Model
    let pin: () -> Void
    let close: () -> Void
    @State private var editor = NoteEditor.Handle()
    @State private var isDeleting = false

    var body: some View {
        if let note = store.book[id] { page(note) } else {
            // Se borró en el iPhone con la nota abierta.
            Text("Esta nota ya no está.").foregroundStyle(Palette.muted).frame(maxWidth: .infinity, maxHeight: .infinity).background(theme.card, in: .rect(cornerRadius: 20))
        }
    }

    private func page(_ note: Note) -> some View {
        let front = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            header(note)
            if note.isReadOnly {
                Notice(String(localized: "Tiene listas, casillas o formato de Notas. Aquí solo se lee, para no estropearla."), action: String(localized: "Abrir")) { store.showInNotes(id) }
            }
            NoteEditor(text: note.content.text, isEditable: !note.isReadOnly, tint: NSColor(note.tint.color), handle: editor) { text in store.edit(id) { $0.text = text } }
            if isDeleting { deleting(note) } else { footer(note) }
        }
        .padding(EdgeInsets(top: 14, leading: 18, bottom: 12, trailing: 14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.isOnCard, true).background(theme.card, in: front).contrastBorder(front).padding(.top, 28)
        .background(alignment: .top) { FolderBack(drop: 14, radius: 20, tab: 0.42).fill(note.tint.color).frame(height: 90) }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func header(_ note: Note) -> some View {
        HStack(spacing: 2) {
            TextField("Título", text: Binding { note.content.title } set: { new in store.edit(id) { $0.title = new } })
                .textFieldStyle(.plain).lettering(.section).disabled(note.isReadOnly).onSubmit { editor.focus() }
            Button(model.isPinned ? "Soltar" : "Dejar a la vista", systemImage: model.isPinned ? "pin.fill" : "pin", action: pin)
                .help(model.isPinned ? "Soltar" : "Dejar a la vista")
            Menu {
                Picker("Color", selection: Binding { note.tint } set: { store.paint(id, $0) }) { ForEach(Note.Tint.allCases, id: \.self) { Text($0.name) } }
                if note.link != nil { Button("Abrir en Notas") { store.showInNotes(id) } }
                Divider()
                Button("Borrar…") { isDeleting = true }
            } label: { Label("Más opciones", systemImage: "ellipsis") }
                .menuStyle(.button).menuIndicator(.hidden)
            Button("Cerrar", systemImage: "xmark", action: close).help("Cerrar")
        }
        .buttonStyle(IconStyle())
    }

    private func footer(_ note: Note) -> some View {
        HStack(spacing: 2) {
            Text(status(note)).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if !note.isReadOnly {
                Button("Casilla", systemImage: "checkmark.square") { editor.toggle(NoteText.open) }.help("Casilla")
                Button("Lista", systemImage: "list.bullet") { editor.toggle(NoteText.bullet) }.help("Lista")
            }
        }
        .buttonStyle(IconStyle()).frame(height: 28)
    }

    private func status(_ note: Note) -> String {
        guard store.isSyncing else { return String(localized: "Solo en este Mac") }
        switch store.status {
        case .failed(let failure): return failure.short
        case .working where note.isPending: return String(localized: "Enviando a Notas…")
        default: return note.isPending ? String(localized: "Pendiente de enviar") : note.link == nil ? String(localized: "Se guarda en Notas al escribir") : String(localized: "En Notas, al día")
        }
    }

    private func deleting(_ note: Note) -> some View {
        HStack(spacing: 8) {
            Text(note.link == nil ? String(localized: "No se podrá recuperar.") : String(localized: "Notas la guarda 30 días."))
                .lettering(.caption).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
            Button("Cancelar") { isDeleting = false }.buttonStyle(.pill)
            Button("Borrar") {
                close()
                store.remove(id)
            }
            .buttonStyle(PillStyle(kind: .danger))
        }
    }
}

extension NotesApp.Failure {
    var short: String {
        switch self {
        case .notAllowed: String(localized: "Falta permiso para usar Notas")
        case .noFolder: String(localized: "No encuentro la carpeta de Notas")
        case .noAnswer: String(localized: "Notas no responde")
        }
    }
}

/// El editor de macOS, que ya trae corrector, dictado y deshacer. Solo existe con la nota abierta.
struct NoteEditor: NSViewRepresentable {
    @MainActor final class Handle {
        fileprivate weak var view: Editor?
        func toggle(_ mark: String) { view?.toggle(mark) }
        func focus() { if let view { view.window?.makeFirstResponder(view) } }
    }
    let text: String
    let isEditable: Bool
    let tint: NSColor
    let handle: Handle
    let changed: (String) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView(), view = Editor(frame: .zero)
        view.autoresizingMask = [.width]
        view.isVerticallyResizable = true
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 0
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        (view.isRichText, view.allowsUndo, view.drawsBackground, view.usesFontPanel) = (false, true, false, false)
        view.delegate = context.coordinator
        view.setAccessibilityLabel(String(localized: "Texto de la nota"))
        scroll.documentView = view
        (scroll.drawsBackground, scroll.hasVerticalScroller, scroll.autohidesScrollers) = (false, true, true)
        handle.view = view
        update(view)
        view.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        // La ventana todavía no está puesta.
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.changed = changed
        if let view = scroll.documentView as? Editor { update(view) }
    }
    private func update(_ view: Editor) {
        if view.isEditable != isEditable { view.isEditable = isEditable }
        let isRecolored = view.tint != tint
        view.tint = tint
        // Mientras se compone un acento el texto todavía no es definitivo.
        if view.string != text, !view.hasMarkedText() {
            let selection = view.selectedRange(), length = (text as NSString).length
            view.string = text
            view.undoManager?.removeAllActions(withTarget: view.textStorage as Any)
            view.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
            view.restyle()
        } else if isRecolored { view.restyle() }
    }
    func makeCoordinator() -> Coordinator { Coordinator(changed: changed) }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var changed: (String) -> Void
        init(changed: @escaping (String) -> Void) { self.changed = changed }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? Editor else { return }
            view.restyle()
            if !view.hasMarkedText() { changed(view.string) }
        }
    }

    @MainActor final class Editor: NSTextView {
        var tint = NSColor.controlAccentColor
        private static let ink = NSColor(Palette.ink), muted = NSColor(Palette.muted), size = 14.0

        /// Casillas del color de la nota y tachado lo que ya está hecho.
        func restyle() {
            guard let textStorage, !hasMarkedText() else { return }
            let all = string as NSString, plain = NSMutableParagraphStyle()
            plain.lineSpacing = 4
            let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: Self.size), .foregroundColor: Self.ink, .paragraphStyle: plain]
            let hanging = plain.mutableCopy() as! NSMutableParagraphStyle
            hanging.headIndent = 20
            textStorage.beginEditing()
            textStorage.setAttributes(base, range: NSRange(location: 0, length: all.length))
            all.enumerateSubstrings(in: NSRange(location: 0, length: all.length), options: .byParagraphs) { [tint] line, range, _, _ in
                guard let line, let mark = NoteText.mark(of: Substring(line)) else { return }
                let head = NSRange(location: range.location, length: 1), rest = NSRange(location: range.location + 2, length: range.length - 2)
                textStorage.addAttribute(.paragraphStyle, value: hanging, range: range)
                textStorage.addAttribute(.foregroundColor, value: tint, range: head)
                if mark != NoteText.bullet { textStorage.addAttribute(.font, value: NSFont.systemFont(ofSize: Self.size + 3), range: head) }
                // Que el texto empiece donde siguen las demás líneas.
                let lead = textStorage.attributedSubstring(from: NSRange(location: range.location, length: 2)).size().width
                textStorage.addAttribute(.kern, value: hanging.headIndent - lead, range: NSRange(location: range.location + 1, length: 1))
                if mark == NoteText.done {
                    textStorage.addAttributes([.foregroundColor: Self.muted, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: rest)
                }
            }
            textStorage.endEditing()
            typingAttributes = base
            insertionPointColor = tint
        }

        private func replace(_ range: NSRange, with new: String, select: NSRange) {
            guard shouldChangeText(in: range, replacementString: new) else { return }
            textStorage?.replaceCharacters(in: range, with: new)
            didChangeText()
            setSelectedRange(select)
        }

        func toggle(_ mark: String) {
            let all = string as NSString, selection = selectedRange(), range = all.lineRange(for: selection)
            var old = all.substring(with: range)
            let ending = old.hasSuffix("\n") ? "\n" : ""
            if !ending.isEmpty { old.removeLast() }
            let new = NoteText.toggled(mark, in: old), length = (new as NSString).length
            let moved = max(range.location, min(selection.location + length - (old as NSString).length, range.location + length))
            replace(range, with: new + ending, select: selection.length > 0 ? NSRange(location: range.location, length: length) : NSRange(location: moved, length: 0))
            window?.makeFirstResponder(self)
        }

        override func insertNewline(_ sender: Any?) {
            let all = string as NSString, selection = selectedRange(), range = all.lineRange(for: NSRange(location: selection.location, length: 0))
            let line = all.substring(with: range).trimmingCharacters(in: .newlines)
            // Con el cursor antes del texto de la línea, Intro es solo Intro.
            guard selection.length == 0, selection.location >= range.location + 2 else { return super.insertNewline(sender) }
            switch NoteText.onReturn(Substring(line)) {
            case .plain: super.insertNewline(sender)
            case .endList: replace(NSRange(location: range.location, length: 2), with: "", select: NSRange(location: range.location, length: 0))
            case .next(let mark): insertText("\n" + mark, replacementRange: selection)
            }
        }

        /// Marcar una casilla con un clic.
        override func mouseDown(with event: NSEvent) {
            if isEditable, let index = box(at: convert(event.locationInWindow, from: nil)) {
                let old = (string as NSString).substring(with: NSRange(location: index, length: 1)), selection = selectedRange()
                return replace(NSRange(location: index, length: 1), with: old == "☐" ? "☑" : "☐", select: selection)
            }
            super.mouseDown(with: event)
        }
        private func box(at point: NSPoint) -> Int? {
            let all = string as NSString
            guard all.length > 0, let window else { return nil }
            let near = characterIndexForInsertion(at: point), line = all.lineRange(for: NSRange(location: min(near, all.length - 1), length: 0))
            guard line.length > 0, "☐☑".contains(all.substring(with: NSRange(location: line.location, length: 1))) else { return nil }
            let onScreen = firstRect(forCharacterRange: NSRange(location: line.location, length: 1), actualRange: nil)
            return onScreen.insetBy(dx: -3, dy: -3).contains(window.convertPoint(toScreen: convert(point, to: nil))) ? line.location : nil
        }
    }
}
