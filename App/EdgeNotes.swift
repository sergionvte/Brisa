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

/// Las notas que asoman por un lado de la pantalla, el derecho mientras no se elija el otro. En reposo son unas marcas finas y nada las vigila: es macOS quien
/// avisa cuando llega el puntero.
@MainActor final class EdgeNotes {
    @MainActor @Observable final class Model {
        fileprivate(set) var isRevealed = false
        fileprivate(set) var hovered: Int?
        fileprivate(set) var isPinned = false
        /// Todo se refleja: el dibujo, el movimiento y dónde cuenta el puntero.
        fileprivate(set) var isOnLeft = false
        fileprivate(set) var drag: Drag?
        fileprivate(set) var hasShelf = true
        fileprivate(set) var isShelfOpen = false
        /// Hay archivos encima, a punto de soltarse.
        fileprivate(set) var isReceiving = false
    }
    /// La pestaña que se está arrastrando: de dónde salió, cuánto se ha movido y el sitio que le toca.
    @MainActor struct Drag: Equatable {
        let id: Note.ID, start: Int
        var row: Int, shift: Double

        /// Lo que se aparta otra para hacerle hueco.
        func gap(at index: Int) -> Double {
            if index > start && index <= row { return -EdgeTabs.step }
            return index < start && index >= row ? EdgeTabs.step : 0
        }
    }

    private static let shut = EdgeTabs.mark, wide = 170.0
    let model = Model()
    private let store = NotesStore.shared, shelf = ShelfStore.shared
    private var tabs: NSPanel?
    private var note: NotePanel?
    private var waiting: Task<Void, Never>?
    private var shrinking: Task<Void, Never>?
    /// Se recogen porque el puntero salió: si vuelve antes de que lleguen, salen otra vez.
    private var isLeaving = false
    /// Soltada, camino de su sitio.
    private var isDropping = false
    private var observers: [NSObjectProtocol] = []
    /// Que no se vean sobre una app a pantalla completa.
    var hidesInFullScreen = false { didSet { if hidesInFullScreen != oldValue { followSpace() } } }
    private var isAway = false
    private var settling: Task<Void, Never>?
    private var spaces: NSObjectProtocol?
    var isOnLeft: Bool {
        get { model.isOnLeft }
        set { if newValue != isOnLeft { remake { model.isOnLeft = newValue } } }
    }

    var hasShelf: Bool {
        get { model.hasShelf }
        set { if newValue != hasShelf { remake { model.hasShelf = newValue } } }
    }
    /// Se está sacando algo del estante: la tarjeta espera aunque se pulse en otra ventana.
    private var isTakingOut = false

    private func remake(_ change: () -> Void) {
        let isShown = tabs != nil
        if isShown {
            close()
            removeTabs()
        }
        change()
        if isShown { showTabs() }
    }

    func start() {
        guard tabs == nil else { return }
        store.load()
        shelf.load()
        store.watchVisits()
        Pointer.worksInBackground
        showTabs()
        observers = [NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }]
        // Solo al cambiar de escritorio, y entrar o salir de pantalla completa lo es.
        spaces = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.hidesInFullScreen else { return }
                self.followSpace()
                // Por si el aviso llega antes de que acabe la animación.
                self.settling?.cancel()
                self.settling = Task {
                    guard (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
                    self.followSpace()
                }
            }
        }
        watchNotes()
    }

    /// Se quitan sobre una app a pantalla completa y vuelven al salir. `.fullScreenNone` no vale: macOS lo pasa por alto en las ventanas
    /// que nacen en un escritorio normal.
    private func followSpace() {
        let goes = hidesInFullScreen && Spaces.isFullScreen()
        guard let tabs, goes != isAway else { return }
        isAway = goes
        if goes {
            waiting?.cancel()
            waiting = nil
            // Una nota fijada vuelve donde estaba; las demás ya se cierran al irse a otra cosa.
            if !model.isPinned { close() }
            reveal(false)
            note?.orderOut(nil)
            tabs.orderOut(nil)
        } else {
            tabs.orderFrontRegardless()
            note?.orderFrontRegardless()
        }
    }

    private func showTabs() {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, false)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .none)
        let view = EdgeView(rootView: AnyView(EdgeTabs(model: model, store: store, shelf: shelf, openShelf: { [weak self] in self?.openShelf() }, open: { [weak self] in self?.open($0) }, add: { [weak self] in self?.add() },
                                                       drag: { [weak self] in self?.drag($0, by: $1) }, drop: { [weak self] in self?.drop() },
                                                       move: { [weak self] in self?.store.move($0, to: $1) }).themed()))
        view.sizingOptions = []
        view.isOnLeft = isOnLeft
        view.pointer = { [weak self] in self?.pointer($0) }
        view.isRevealed = { [weak self] in self.map { $0.model.isRevealed || $0.isLeaving } ?? false }
        if hasShelf { view.drops = drops { [weak self] in self?.receive($0) } }
        panel.contentView = view
        tabs = panel
        place()
        isAway = hidesInFullScreen && Spaces.isFullScreen()
        if !isAway { panel.orderFrontRegardless() }
    }

    private func removeTabs() {
        waiting?.cancel()
        shrinking?.cancel()
        (waiting, shrinking, isLeaving) = (nil, nil, false)
        tabs?.orderOut(nil)
        tabs?.contentView = nil
        tabs = nil
        settle()
        (model.isRevealed, model.hovered, model.isReceiving) = (false, nil, false)
    }

    func stop() {
        close()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        settling?.cancel()
        spaces.map(NSWorkspace.shared.notificationCenter.removeObserver)
        spaces = nil
        removeTabs()
        store.stop()
    }

    /// Cuántas pestañas hay decide el alto del panel.
    private func watchNotes() {
        let count = store.book.notes.count
        withObservationTracking { _ = store.book.notes.count } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.tabs != nil else { return }
                // Borrada desde Notas con ella abierta: se cierra como las demás.
                if let id = self.store.openID, self.store.book[id] == nil { self.close() }
                // Con las pestañas a la vista no se encoge ni se recoloca bajo el puntero; ya lo hará al recogerse.
                let isFewer = self.store.book.notes.count < count
                if !(isFewer && self.model.isRevealed) { self.place() }
                self.watchNotes()
            }
        }
    }

    private var screen: NSScreen? { NSScreen.screens.first }

    private func place() {
        guard let tabs, let area = screen?.visibleFrame else { return }
        let resting = EdgeTabs.height(of: max(store.book.onEdge.count, 1)), top = (area.midY + resting / 2).rounded() + EdgeTabs.air
        // En reposo el estante también asoma, así que el panel llega hasta él.
        let height = (model.isRevealed || hasShelf ? EdgeTabs.height(of: shelfRow + (hasShelf ? 1 : 0)) : resting) + 2 * EdgeTabs.air, width = model.isRevealed ? Self.wide : Self.shut
        tabs.setFrame(NSRect(x: isOnLeft ? area.minX : area.maxX - width, y: top - height, width: width, height: height), display: true)
    }

    /// Debajo de las notas, de «Más…» y de «Nueva».
    private var shelfRow: Int { store.book.onEdge.count + 1 + (store.book.others.isEmpty ? 0 : 1) }

    // MARK: Puntero

    /// Distancia desde arriba, o nulo al salir.
    private func pointer(_ y: Double?) {
        // Con archivos en la mano manda `receive`.
        if model.isReceiving { return }
        if model.drag != nil {
            // Con una pestaña en la mano no se recogen. Si macOS cortó el gesto sin avisar, se suelta aquí.
            if !isDropping && NSEvent.pressedMouseButtons & 1 == 0 { drop() }
            return
        }
        // Al salir se queda marcada hasta recogerse: apagarla antes haría la salida en dos pasos.
        if let y {
            let row = Int(((y - EdgeTabs.air) / (EdgeTabs.row + EdgeTabs.gap)).rounded(.down))
            if model.hovered != row { model.hovered = row }
        }
        if (y != nil) == model.isRevealed {
            waiting?.cancel()
            waiting = nil
        } else if waiting == nil {
            // Un instante de calma: ir a la barra de desplazamiento de una ventana no debe sacarlas. Si se estaban yendo, vuelven ya.
            let delay = y == nil ? 60 : isLeaving ? 0 : 100
            waiting = Task {
                try? await Task.sleep(for: .milliseconds(delay))
                guard !Task.isCancelled else { return }
                waiting = nil
                reveal(y != nil)
                isLeaving = y == nil
            }
        }
    }

    private func drag(_ id: Note.ID, by distance: Double) {
        let notes = store.book.onEdge
        guard notes.count > 1, model.isRevealed, !isDropping, let start = notes.firstIndex(where: { $0.id == id }) else { return }
        waiting?.cancel()
        waiting = nil
        let shift = min(max(distance, -Double(start) * EdgeTabs.step), Double(notes.count - 1 - start) * EdgeTabs.step)
        let row = start + Int((shift / EdgeTabs.step).rounded())
        if let drag = model.drag, drag.row != row { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        model.drag = Drag(id: id, start: start, row: row, shift: shift)
        NSCursor.closedHand.set()
    }

    /// Va hasta su hueco y, ya quieta, se cambia el orden de verdad: así no hay salto.
    private func drop() {
        guard var drag = model.drag, !isDropping else { return }
        isDropping = true
        drag.shift = Double(drag.row - drag.start) * EdgeTabs.step
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .snappy(duration: 0.2)) { model.drag = drag } completion: { [weak self] in
            guard let self else { return }
            settle()
            (tabs?.contentView as? EdgeView)?.look()
        }
    }
    private func settle() {
        isDropping = false
        guard let drag = model.drag else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            store.move(drag.id, to: drag.row)
            (model.drag, model.hovered) = (nil, model.isRevealed ? drag.row : nil)
        }
    }

    /// Con un gesto del trackpad: las saca, y si nadie se acerca se recogen solas.
    func toggle() {
        guard tabs != nil, !isAway else { return }
        waiting?.cancel()
        waiting = nil
        if model.isRevealed { reveal(false) } else { peek(for: 4) }
    }
    private func peek(for seconds: Double) {
        reveal(true)
        waiting?.cancel()
        waiting = Task {
            guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
            waiting = nil
            reveal(false)
        }
    }

    /// Desde el menú de la nota: las pestañas asoman un momento para que se vea el sitio nuevo.
    private func move(_ id: Note.ID, by rows: Int) {
        guard model.drag == nil, let row = store.book.onEdge.firstIndex(where: { $0.id == id }) else { return }
        peek(for: 1.6)
        store.move(id, to: row + rows)
    }

    private func reveal(_ shows: Bool) {
        guard shows != model.isRevealed else { return }
        shrinking?.cancel()
        isLeaving = false
        if shows {
            store.glanced()
            model.isRevealed = true
            place()
            // Por delante de una nota que se haya dejado a la vista.
            tabs?.orderFrontRegardless()
        } else {
            settle()
            (model.isRevealed, model.hovered) = (false, nil)
            // El panel encoge cuando las pestañas ya han vuelto al borde.
            shrinking = Task {
                guard (try? await Task.sleep(for: .milliseconds(480))) != nil else { return }
                isLeaving = false
                place()
            }
        }
    }

    // MARK: Estante

    private func drops(_ entered: @escaping (Bool) -> Void) -> Drops {
        Drops(entered: entered) { [weak self] urls in
            guard let self else { return }
            entered(false)
            Task {
                await self.shelf.add(urls)
                // Que se vea que han llegado; si el puntero se queda cerca, siguen fuera.
                guard self.model.isRevealed else { return }
                (self.tabs?.contentView as? EdgeView)?.look()
                self.peek(for: 2)
            }
        }
    }

    /// Al llegar con archivos salen al momento, para que haya dónde soltarlos.
    private func receive(_ isIn: Bool) {
        waiting?.cancel()
        waiting = nil
        (model.isReceiving, model.hovered) = (isIn, isIn ? shelfRow : model.hovered)
        if isIn { return reveal(true) }
        waiting = Task {
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
            waiting = nil
            reveal(false)
        }
    }

    private func openShelf() {
        waiting?.cancel()
        waiting = nil
        let row = shelfRow, wasOpen = model.isShelfOpen
        reveal(false)
        close()
        if wasOpen { return }
        model.isShelfOpen = true
        Task { await shelf.locate() }
        let host = present(AnyView(ShelfView(store: shelf, model: model, pin: { [weak self] in self?.model.isPinned.toggle() }, close: { [weak self] in self?.close() },
                                             dragging: { [weak self] in self?.takeOut($0) }).themed()), size: ShelfView.size, row: row) {}
        host?.drops = drops { [weak self] in self?.model.isReceiving = $0 }
    }

    private func takeOut(_ isStarting: Bool) {
        isTakingOut = isStarting
        // Se soltó en una app que ahora está delante: la tarjeta ya no pinta nada ahí.
        if !isStarting, !model.isPinned, note?.isKeyWindow == false { close() }
    }

    // MARK: Nota

    private func add() {
        // Primero se cierra la que haya: al cerrar se descartan las vacías, y la nueva lo está.
        close()
        open(store.add())
    }

    private func open(_ id: Note.ID) {
        waiting?.cancel()
        waiting = nil
        let row = row(of: id)
        reveal(false)
        if store.openID == id, note != nil { return close() }
        close()
        guard screen != nil else { return }
        store.opened(id)
        present(AnyView(NoteView(id: id, store: store, model: model, pin: { [weak self] in self?.model.isPinned.toggle() },
                                 move: { [weak self] in self?.move(id, by: $0) }, close: { [weak self] in self?.close() }).themed()), size: NoteView.size, row: row) { [weak self] in self?.store.attended() }
        // Una nota nueva empieza por el título; Intro pasa al texto.
        if store.book[id]?.content.isBlank == true, let title = note?.contentView.flatMap(Self.titleField) { note?.makeFirstResponder(title) }
    }

    /// La tarjeta sale de su pestaña y se queda junto al borde.
    @discardableResult private func present(_ view: AnyView, size: CGSize, row: Int?, approached: @escaping () -> Void) -> NoteHost? {
        guard let area = screen?.visibleFrame else { return nil }
        let host = NoteHost(rootView: view, approached: approached), panel = NotePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .none)
        panel.isMovableByWindowBackground = true
        panel.leave = { [weak self] in if self?.model.isPinned == false, self?.isTakingOut == false { self?.close() } }
        panel.cancel = { [weak self] in self?.close() }
        panel.contentView = host
        let place = NSRect(x: isOnLeft ? area.minX + 18 : area.maxX - size.width - 18, y: (area.midY - size.height / 2).rounded(), width: size.width, height: size.height)
        panel.setFrame(place, display: false)
        panel.alphaValue = 0
        // Dibujada antes de moverse: si no, el principio del movimiento se pierde.
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        note = panel
        panel.makeKeyAndOrderFront(nil)
        panel.motion = NoteMotion(panel, from: away(from: place, row: row), isOnLeft: isOnLeft)
        panel.motion?.run(to: 1)
        return host
    }

    private func close() {
        guard let note else { return }
        // Primero se olvida: al ocultarse deja de ser la ventana activa y volvería a pasar por aquí.
        self.note = nil
        model.isPinned = false
        (note.leave, note.cancel, note.ignoresMouseEvents) = (nil, nil, true)
        note.makeFirstResponder(nil)
        // Lo que se va es una foto: la nota ya está guardada, y quizá borrada.
        note.contentView = note.contentView.flatMap(Self.picture)
        let from = model.isShelfOpen ? shelfRow : store.openID.flatMap(row)
        (model.isShelfOpen, model.isReceiving, isTakingOut) = (false, false, false)
        if store.openID != nil { store.closed() }
        place()
        note.motion?.leave(to: away(from: note.frame, row: from)) {
            note.orderOut(nil)
            note.contentView = nil
            note.motion = nil
        }
    }

    private func row(of id: Note.ID) -> Int? { store.book.onEdge.firstIndex { $0.id == id } }

    /// Hacia su pestaña: junto al borde y a la altura donde asoma. Con el movimiento reducido solo aparece y desaparece.
    private func away(from frame: NSRect, row: Int?) -> NSRect {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return frame }
        let tab = tabs.flatMap { tabs in row.map { tabs.frame.maxY - EdgeTabs.air - EdgeTabs.height(of: $0 + 1) + EdgeTabs.row / 2 } } ?? frame.midY
        return frame.offsetBy(dx: isOnLeft ? -44 : 44, dy: (tab - frame.midY) * 0.3)
    }

    private static func titleField(in view: NSView) -> NSTextField? {
        (view as? NSTextField) ?? view.subviews.lazy.compactMap(titleField).first
    }

    private static func picture(of view: NSView) -> NSView? {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        let view = NSImageView(image: image)
        view.imageScaling = .scaleAxesIndependently
        return view
    }

    /// Los botones responden al primer clic aunque la ventana no sea la activa.
    fileprivate class FirstClickView: NSHostingView<AnyView> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        /// Archivos que se arrastran hasta aquí desde otra app.
        var drops: Drops? { didSet { if drops == nil { unregisterDraggedTypes() } else { registerForDraggedTypes([.fileURL]) } } }
        /// Nunca «mover»: el archivo se queda donde está. Lo que sale del propio estante no vuelve a entrar.
        private func answer(_ info: NSDraggingInfo) -> NSDragOperation {
            guard drops != nil, info.draggingSource == nil else { return [] }
            return [.generic, .link, .copy].first { info.draggingSourceOperationMask.contains($0) } ?? []
        }
        override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
            let answer = answer(info)
            if answer != [] { drops?.entered(true) }
            return answer
        }
        override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation { answer(info) }
        override func draggingExited(_ info: NSDraggingInfo?) { if info?.draggingSource == nil { drops?.entered(false) } }
        override func prepareForDragOperation(_ info: NSDraggingInfo) -> Bool { answer(info) != [] }
        override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
            let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
            guard !urls.isEmpty else {
                drops?.entered(false)
                return false
            }
            drops?.dropped(urls)
            return true
        }
    }
    fileprivate struct Drops {
        let entered: (Bool) -> Void
        let dropped: ([URL]) -> Void
    }

    private final class EdgeView: FirstClickView {
        var pointer: ((Double?) -> Void)?
        var isRevealed: (() -> Bool)?
        var isOnLeft = false
        /// Sigue sola al tamaño de la vista: basta con ponerla una vez.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, area == nil else { return }
            let new = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
            addTrackingArea(new)
            area = new
        }
        private var area: NSTrackingArea?
        private func report(_ event: NSEvent) { report(at: event.locationInWindow) }
        /// Tras arrastrar, macOS no avisa de dónde ha quedado el puntero.
        func look() {
            guard let window else { return }
            if window.frame.contains(NSEvent.mouseLocation) { report(at: window.mouseLocationOutsideOfEventStream) } else {
                NSCursor.arrow.set()
                pointer?(nil)
            }
        }
        private func report(at place: NSPoint) {
            let point = convert(place, from: nil)
            // Desde el lado de dentro hacia el borde.
            let x = isOnLeft ? bounds.width - point.x : point.x
            // Mientras vuelven al borde el panel sigue siendo ancho, pero solo cuenta la franja que quedará.
            let isOut = isRevealed?() == true, y = isFlipped ? point.y : bounds.height - point.y
            // El panel es mayor que las pestañas, por la sombra: solo cuenta lo que se ve y un margen mínimo.
            let isInside = isOut ? x >= bounds.width - EdgeTabs.hovered - EdgeTabs.slack && y >= EdgeTabs.air - EdgeTabs.slack && y <= bounds.height - EdgeTabs.air + EdgeTabs.slack
                : x >= bounds.width - EdgeTabs.mark
            let isOnTab = isOut && x >= bounds.width - EdgeTabs.out && EdgeTabs.isTab(at: y, height: bounds.height)
            (isOnTab ? NSCursor.pointingHand : .arrow).set()
            pointer?(isInside ? y : nil)
        }
        override func cursorUpdate(with event: NSEvent) { report(event) }
        override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); report(event) }
        override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); report(event) }
        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            // Al cambiar de tamaño macOS también avisa, con el puntero todavía dentro.
            guard let window, !window.frame.contains(NSEvent.mouseLocation) else { return }
            NSCursor.arrow.set()
            pointer?(nil)
        }
    }

    /// Decide el puntero en toda la nota: la barra de texto solo donde se escribe, la mano en las casillas y la flecha en lo demás.
    fileprivate final class NoteHost: FirstClickView {
        private let approached: () -> Void
        private var isMenuOpen = false
        private var observers: [NSObjectProtocol] = []

        init(rootView: AnyView, approached: @escaping () -> Void) {
            self.approached = approached
            super.init(rootView: rootView)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
            // Un menú abierto encima del texto no es texto.
            observers = [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)].map { name, opens in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.menu(opens) } }
            }
        }
        required init(rootView: AnyView) { fatalError("Se crea con init(rootView:approached:)") }
        required init?(coder: NSCoder) { nil }
        override func viewWillMove(toWindow new: NSWindow?) {
            super.viewWillMove(toWindow: new)
            guard new == nil else { return }
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
        }

        private func menu(_ opens: Bool) {
            guard opens != isMenuOpen else { return }
            isMenuOpen = opens
            if opens {
                window?.disableCursorRects()
                NSCursor.arrow.set()
            } else { window?.enableCursorRects() }
        }

        func cursor(at place: NSPoint) -> NSCursor {
            guard !isMenuOpen, let superview else { return .arrow }
            var view = hitTest(superview.convert(place, from: nil))
            while let now = view, now !== self {
                if let editor = now as? NoteEditor.Editor { return editor.isOnBox(place) ? .pointingHand : .iBeam }
                if let field = now as? NSTextField { return field.isEditable ? .iBeam : .arrow }
                view = now.superview
            }
            return .arrow
        }
        func point(_ event: NSEvent) { cursor(at: event.locationInWindow).set() }
        override func cursorUpdate(with event: NSEvent) { point(event) }
        override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); point(event) }
        override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); approached(); point(event) }
        override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); NSCursor.arrow.set() }
    }

    private final class NotePanel: NSPanel {
        var motion: NoteMotion?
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

/// El muelle de la nota, entre su pestaña (0) y su sitio (1). Al cambiar de idea sigue desde donde esté y con la velocidad que lleve.
/// Solo trabaja mientras algo se mueve.
@MainActor private final class NoteMotion: NSObject {
    private unowned let panel: NSPanel
    private let isOnLeft: Bool
    private var away: NSRect, home: NSRect
    private var value = 0.0, speed = 0.0, goal = 1.0, response = 0.34
    /// Al irse encoge un poco, desde el valor en que empezó.
    private var shrinksFrom: Double?
    private var link: CADisplayLink?
    private var done: (() -> Void)?

    init(_ panel: NSPanel, from away: NSRect, isOnLeft: Bool) {
        (self.panel, self.away, self.isOnLeft, home) = (panel, away, isOnLeft, panel.frame)
        super.init()
        draw()
    }

    func run(to goal: Double) {
        self.goal = goal
        guard link == nil else { return }
        guard let link = (panel.screen ?? NSScreen.main)?.displayLink(target: self, selector: #selector(step)) else { return finish() }
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func leave(to away: NSRect, then done: @escaping () -> Void) {
        // Pudo moverse a mano: se recoge desde donde la dejaron.
        if link == nil { (home, self.away) = (panel.frame, away) }
        (shrinksFrom, response, self.done) = (panel.frame.origin == away.origin ? nil : max(value, 0.01), 0.26, done)
        run(to: 0)
    }

    @objc private func step(_ link: CADisplayLink) {
        // Muelle sin rebote, resuelto de forma exacta: va igual a 60 que a 120 Hz.
        let time = min(link.targetTimestamp - link.timestamp, 1 / 30), pull = 2 * Double.pi / response
        let gap = value - goal, push = speed + pull * gap, fade = exp(-pull * time)
        value = goal + (gap + push * time) * fade
        speed = (push - pull * (gap + push * time)) * fade
        if abs(value - goal) < 0.004, abs(speed) < 0.1 { finish() } else { draw() }
    }

    private func finish() {
        link?.invalidate()
        link = nil
        (value, speed) = (goal, 0)
        draw()
        let done = done
        self.done = nil
        done?()
    }

    private func draw() {
        let scale = shrinksFrom.map { 0.88 + 0.12 * min(value / $0, 1) } ?? 1
        let width = home.width * scale, height = home.height * scale
        let middle = away.midY + (home.midY - away.midY) * value
        // Encoge hacia su borde.
        let left = away.minX + (home.minX - away.minX) * value, x = isOnLeft ? left : left + home.width - width
        panel.setFrame(NSRect(x: x, y: middle - height / 2, width: width, height: height), display: scale != 1)
        panel.alphaValue = min(max(value * 1.15, 0), 1)
    }
}

/// macOS solo hace caso al puntero de la app activa, y las notas se usan con otra delante: sin esto se quedaría la barra de texto de esa otra.
@MainActor private enum Pointer {
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    static let worksInBackground: Void = {
        guard let connection = Spaces.connection?(), let set: SetProperty = Spaces.symbol("SLSSetConnectionProperty") else { return }
        _ = set(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }()
}

// MARK: Pestañas

struct EdgeTabs: View {
    /// `mark` es lo que asoma en reposo; `air`, el sitio de la sombra por arriba y por abajo.
    static let row = 34.0, gap = 8.0, step = row + gap, mark = 7.0, air = 10.0
    static let out = 137.0, hovered = 147.0
    /// Cuánto puede salirse el puntero sin que cuente como irse.
    static let slack = 4.0
    static func height(of rows: Int) -> Double { Double(rows) * (row + gap) - gap }
    /// Falso en el hueco entre dos y en el aire de arriba y de abajo.
    static func isTab(at y: Double, height: Double) -> Bool {
        let inside = y - air
        return inside >= 0 && y < height - air && inside.truncatingRemainder(dividingBy: row + gap) < row
    }

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: EdgeNotes.Model
    let store: NotesStore
    let shelf: ShelfStore
    let openShelf: () -> Void
    let open: (Note.ID) -> Void
    let add: () -> Void
    let drag: (Note.ID, Double) -> Void
    let drop: () -> Void
    let move: (Note.ID, Int) -> Void

    var body: some View {
        let notes = store.book.onEdge, others = store.book.others, more = others.isEmpty ? 0 : 1
        VStack(alignment: inner, spacing: Self.gap) {
            ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                Button { open(note.id) } label: { label(note.tint.color) { Text(note.name).lineLimit(1) } }
                    .accessibilityLabel(note.name)
                    .accessibilityActions {
                        if index > 0 { Button("Subir") { move(note.id, index - 1) } }
                        if index < notes.count - 1 { Button("Bajar") { move(note.id, index + 1) } }
                    }
                    .accessibilityAddTraits(note.id == store.openID ? .isSelected : [])
                    .modifier(slide(index, isOpen: note.id == store.openID))
                    // Un clic la abre; en cuanto se mueve un poco, es arrastrarla.
                    .highPriorityGesture(DragGesture(minimumDistance: 5, coordinateSpace: .global).onChanged { drag(note.id, $0.translation.height) }.onEnded { _ in drop() })
                    .modifier(Moved(drag: model.drag, id: note.id, index: index))
                    .transition(.move(edge: model.isOnLeft ? .leading : .trailing).combined(with: .opacity))
            }
            if !others.isEmpty {
                Menu { ForEach(others) { note in Button(note.name) { open(note.id) } } } label: { label(nil) { Text("Más…") } }
                    .menuStyle(.button).menuIndicator(.hidden).modifier(slide(notes.count, hides: true))
            }
            // Sin notas es la que asoma, para enseñar dónde están.
            Button(action: add) { label(notes.isEmpty ? theme.accent : nil) { Label("Nueva", systemImage: "plus") } }
                .modifier(slide(notes.count + more, hides: !notes.isEmpty))
            if model.hasShelf {
                let count = shelf.items.count
                Button(action: openShelf) {
                    label(theme.accent) {
                        HStack(spacing: 6) {
                            Image(systemName: count == 0 ? "tray" : "tray.full")
                            Text(model.isReceiving ? "Suelta aquí" : "Estante").lineLimit(1)
                            if count > 0 && !model.isReceiving { Text(verbatim: "\(count)").foregroundStyle(Palette.muted).monospacedDigit() }
                        }
                    }
                }
                .accessibilityLabel(count == 0 ? String(localized: "Estante, vacío") : String(localized: "Estante, \(count)"))
                .accessibilityAddTraits(model.isShelfOpen ? .isSelected : [])
                .modifier(slide(notes.count + more + 1, isOpen: model.isShelfOpen || model.isReceiving && !model.isShelfOpen))
            }
        }
        // Si una se borra en Notas con las pestañas a la vista, las demás ocupan su sitio.
        .animation(model.isRevealed && !reduceMotion ? .smooth(duration: 0.3) : nil, value: notes.map(\.id))
        .buttonStyle(TabStyle(isOnLeft: model.isOnLeft)).padding(.vertical, Self.air)
        .frame(width: Self.hovered, alignment: side)
        // Con mínimo cero, para que en reposo quede pegada al borde: el panel es más estrecho que ella.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: model.isOnLeft ? .topLeading : .topTrailing)
    }

    /// El lado de dentro, donde está el color; por el otro la pestaña sigue más allá del borde.
    private var side: Alignment { model.isOnLeft ? .trailing : .leading }
    private var inner: HorizontalAlignment { side.horizontal }

    /// Siempre está entera: lo que cambia es cuánto asoma.
    private func label(_ color: Color?, @ViewBuilder text: () -> some View) -> some View {
        let isOnLeft = model.isOnLeft
        return HStack(spacing: 0) {
            let stripe = (color ?? .clear).frame(width: Self.mark).animation(.easeOut(duration: 0.25), value: color)
            let name = text().font(.system(size: 13, weight: .semibold)).padding(isOnLeft ? .trailing : .leading, color == nil ? 5 : 10)
                .padding(isOnLeft ? .leading : .trailing, 12).frame(width: Self.out, alignment: side)
            if isOnLeft {
                Spacer(minLength: 0)
                name
                stripe
            } else {
                stripe
                name
                Spacer(minLength: 0)
            }
        }
        .frame(width: Self.hovered + 20, height: Self.row)
    }

    private func slide(_ index: Int, hides: Bool = false, isOpen: Bool = false) -> Slide {
        Slide(isOut: model.isRevealed, isHovered: model.isRevealed && (model.drag?.start ?? model.hovered) == index, delay: Double(min(index, 9)) * 0.014,
              rest: hides ? Self.hovered + 12 : Self.hovered - Self.mark, peek: Self.hovered - Self.out, isOnLeft: model.isOnLeft, isOpen: isOpen)
    }

    /// La que se arrastra va con el puntero, por delante; las demás le hacen hueco.
    private struct Moved: ViewModifier {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let drag: EdgeNotes.Drag?, id: Note.ID, index: Int

        func body(content: Content) -> some View {
            let isHeld = drag?.id == id, gap = isHeld ? 0 : drag?.gap(at: index) ?? 0
            content.offset(y: gap).animation(drag == nil || reduceMotion ? nil : .snappy(duration: 0.22), value: gap)
                .offset(y: isHeld ? drag?.shift ?? 0 : 0).zIndex(isHeld ? 1 : 0)
        }
    }

    /// Un muelle por pestaña: si el puntero se va a medias, vuelve desde donde esté.
    private struct Slide: ViewModifier {
        @Environment(\.theme) private var theme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let isOut: Bool, isHovered: Bool, delay: Double, rest: Double, peek: Double, isOnLeft: Bool, isOpen: Bool

        func body(content: Content) -> some View {
            // La misma forma dentro y fuera: si cambiara al moverse, se vería el salto.
            let left = isOnLeft ? 0.0 : 9, right = isOnLeft ? 9.0 : 0
            let shape = UnevenRoundedRectangle(topLeadingRadius: left, bottomLeadingRadius: left, bottomTrailingRadius: right, topTrailingRadius: right, style: .continuous)
            content
                .background(isHovered ? theme.chip : theme.card).clipShape(shape).contrastBorder(shape).contentShape(shape)
                // La nota abierta: un aro, y asoma tanto como la que está bajo el puntero.
                .overlay { if isOpen && isOut { shape.strokeBorder(theme.accent, lineWidth: 2) } }
                .shadow(color: .black.opacity(isOut ? isHovered ? 0.3 : 0.2 : 0), radius: isHovered ? 7 : 5, y: 2)
                // Se mueve entera: sin esto, el color y el texto irían cada uno a su ritmo.
                .geometryGroup()
                .offset(x: (!isOut ? rest : isHovered || isOpen ? 0 : peek) * (isOnLeft ? -1 : 1))
                // La que está bajo el puntero sale la primera.
                .animation(reduceMotion ? nil : isOut ? .snappy(duration: 0.22) : .smooth(duration: 0.36), value: isHovered || isOpen)
                // Una tras otra al salir; al recogerse, todas a una.
                .animation(reduceMotion ? nil : isOut ? .snappy(duration: 0.32, extraBounce: 0.04).delay(delay) : .smooth(duration: 0.36), value: isOut)
                .frame(width: EdgeTabs.hovered, alignment: isOnLeft ? .trailing : .leading)
        }
    }

    private struct TabStyle: ButtonStyle {
        let isOnLeft: Bool
        func makeBody(configuration: Configuration) -> some View {
            // Responde entera, también donde no hay letras.
            configuration.label.contentShape(.rect).brightness(configuration.isPressed ? 0.06 : 0).offset(x: configuration.isPressed ? isOnLeft ? -3 : 3 : 0)
                .animation(configuration.isPressed ? nil : .snappy(duration: 0.2), value: configuration.isPressed)
        }
    }
}

// MARK: Nota

struct NoteView: View {
    static let size = CGSize(width: 340, height: 560)

    @Environment(\.theme) private var theme
    let id: Note.ID
    let store: NotesStore
    let model: EdgeNotes.Model
    let pin: () -> Void
    let move: (Int) -> Void
    let close: () -> Void
    @State private var editor = NoteEditor.Handle()
    @State private var isDeleting = false
    @State private var last: Note?

    var body: some View {
        // Si se borra en Notas con la nota abierta, se va con lo último que tenía.
        Group { if let note = store.book[id] ?? last { page(note) } }
            .onChange(of: store.book[id], initial: true) { _, new in if let new { last = new } }
    }

    private func page(_ note: Note) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            header(note)
            if note.isReadOnly {
                Notice(String(localized: "Tiene fotos, listas, casillas o formato de Notas. Aquí solo se lee el texto, para no estropearla."), action: String(localized: "Abrir")) { store.showInNotes(id) }
            }
            NoteEditor(text: note.content.text, isEditable: !note.isReadOnly, startsHere: !note.content.isBlank, tint: NSColor(note.tint.color), check: NSColor(theme.accent), tick: NSColor(theme.onAccent), handle: editor) { text in store.edit(id) { $0.text = text } }
            ZStack {
                if isDeleting { deleting(note).transition(.opacity) } else { footer(note).transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.15), value: isDeleting)
        }
        .padding(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.isOnCard, true)
        // Lisa y opaca: el cristal de macOS ocupaba unos 6 MB más y obligaba a desenfocar lo de detrás sin parar.
        .background(theme.card, in: shape).contrastBorder(shape)
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func header(_ note: Note) -> some View {
        HStack(spacing: 9) {
            Circle().fill(note.tint.color).frame(width: 11, height: 11).animation(.easeOut(duration: 0.25), value: note.tint).accessibilityHidden(true)
            TextField("Título", text: Binding { note.content.title } set: { new in store.edit(id) { $0.title = new } })
                .textFieldStyle(.plain).lettering(.section).disabled(note.isReadOnly).onSubmit { editor.focus() }
            HStack(spacing: 0) {
                Button(model.isPinned ? "Soltar" : "Dejar a la vista", systemImage: model.isPinned ? "pin.fill" : "pin", action: pin)
                    .contentTransition(.symbolEffect(.replace)).animation(.snappy(duration: 0.25), value: model.isPinned)
                    .help(model.isPinned ? "Soltar" : "Dejar a la vista")
                Menu {
                    Picker("Color", selection: Binding { note.tint } set: { store.paint(id, $0) }) {
                        ForEach(Note.Tint.allCases, id: \.self) { Label($0.name, systemImage: $0 == note.tint ? "checkmark.circle.fill" : "circle.fill").tint($0.color) }
                    }
                    .pickerStyle(.palette).paletteSelectionEffect(.custom)
                    let edge = store.book.onEdge
                    if edge.count > 1, let row = edge.firstIndex(where: { $0.id == id }) {
                        Button("Subir", systemImage: "arrow.up") { move(-1) }.disabled(row == 0)
                        Button("Bajar", systemImage: "arrow.down") { move(1) }.disabled(row == edge.count - 1)
                        Divider()
                    }
                    if note.link != nil { Button("Abrir en Notas") { store.showInNotes(id) } }
                    Divider()
                    Button("Borrar…") { isDeleting = true }
                } label: { Label("Más opciones", systemImage: "ellipsis") }
                    .menuStyle(.button).menuIndicator(.hidden)
                Button("Cerrar", systemImage: "xmark", action: close).help("Cerrar")
            }
            .modifier(ButtonGroup())
        }
        .buttonStyle(IconStyle())
    }

    private func footer(_ note: Note) -> some View {
        HStack(spacing: 8) {
            Text(status(note)).contentTransition(.opacity).animation(.easeOut(duration: 0.2), value: status(note)).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if !note.isReadOnly {
                HStack(spacing: 0) {
                    Button("Casilla", systemImage: "checkmark.square") { editor.toggle(NoteText.open) }.help("Casilla")
                    Button("Lista", systemImage: "list.bullet") { editor.toggle(NoteText.bullet) }.help("Lista")
                }
                .modifier(ButtonGroup())
            }
        }
        .buttonStyle(IconStyle()).frame(height: 32)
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

/// Los botones que van juntos comparten su fondo.
struct ButtonGroup: ViewModifier {
    @Environment(\.theme) private var theme
    // El realce al pasar el puntero va sobre `chip`, no sobre la tarjeta.
    func body(content: Content) -> some View { content.environment(\.isOnCard, false).padding(2).background(theme.chip, in: .rect(cornerRadius: 11, style: .continuous)) }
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
    /// Si el cursor empieza aquí al abrir la nota.
    let startsHere: Bool
    let tint: NSColor
    let check: NSColor, tick: NSColor
    let handle: Handle
    let changed: (String) -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView(), view = Editor(frame: .zero)
        // Las casillas se dibujan sobre las líneas, y sus medidas las da el motor de texto clásico: pedirlo lo activa.
        // Con las alturas exactas: si las estima, una nota larga salta hacia arriba al escribir.
        view.layoutManager?.allowsNonContiguousLayout = false
        view.autoresizingMask = [.width]
        view.isVerticallyResizable = true
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 0
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        (view.isRichText, view.allowsUndo, view.drawsBackground, view.usesFontPanel) = (false, true, false, false)
        view.delegate = context.coordinator
        view.textStorage?.delegate = view
        view.setAccessibilityLabel(String(localized: "Texto de la nota"))
        scroll.documentView = view
        (scroll.drawsBackground, scroll.hasVerticalScroller, scroll.autohidesScrollers) = (false, true, true)
        handle.view = view
        update(view)
        view.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        // La ventana todavía no está puesta.
        if startsHere { DispatchQueue.main.async { view.window?.makeFirstResponder(view) } }
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.changed = changed
        if let view = scroll.documentView as? Editor { update(view) }
    }
    private func update(_ view: Editor) {
        if view.isEditable != isEditable { view.isEditable = isEditable }
        let isRecolored = view.tint != tint || view.check != check
        (view.tint, view.check, view.tick) = (tint, check, tick)
        // Mientras se compone un acento el texto todavía no es definitivo.
        if view.shown != text, !view.hasMarkedText() {
            let selection = view.selectedRange(), length = (text as NSString).length
            (view.string, view.shown) = (text, text)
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
            view.restyleEdited()
            guard !view.hasMarkedText() else { return }
            // El texto que da AppKit es lento de comparar, y se compara varias veces por letra: se pasa a uno de Swift.
            view.shown = view.string
            view.shown.makeContiguousUTF8()
            changed(view.shown)
        }
    }

    @MainActor final class Editor: NSTextView, @preconcurrency NSTextStorageDelegate {
        var tint = NSColor.controlAccentColor
        /// La casilla marcada, igual que en el resto de Brisa.
        var check = NSColor.controlAccentColor, tick = NSColor.white
        /// Lo mismo que `string`, listo para comparar.
        var shown = ""
        private static let ink = NSColor(Palette.ink), muted = NSColor(Palette.muted), size = 14.5

        /// Sitio para las casillas y los puntos, que pone `draw`, y tachado lo que ya está hecho.
        func restyle() { restyle(NSRange(location: 0, length: (string as NSString).length)) }

        /// Lo escrito desde el último repaso. Repasar la nota entera a cada letra se notaba en las largas.
        private var edited: NSRange?
        func textStorage(_ textStorage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions, range: NSRange, changeInLength delta: Int) {
            guard mask.contains(.editedCharacters) else { return }
            guard let old = edited else { return edited = range }
            // Varios cambios sin repasar entre medias, como al aceptar una palabra que propone macOS: el tramo que los cubre todos.
            let start = min(old.location, range.location)
            edited = NSRange(location: start, length: min(max(NSMaxRange(old) + max(delta, 0), NSMaxRange(range)), textStorage.length) - start)
        }
        func restyleEdited() {
            guard let edited, !hasMarkedText() else { return }
            let all = string as NSString, start = min(edited.location, all.length)
            // Una letra más: al partir una línea, el resto pasa a ser otra.
            restyle(all.lineRange(for: NSRange(location: start, length: min(edited.length + 1, all.length - start))))
        }

        private func restyle(_ part: NSRange) {
            guard let textStorage, !hasMarkedText() else { return }
            edited = nil
            let all = string as NSString, plain = NSMutableParagraphStyle()
            plain.lineSpacing = 3
            let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: Self.size), .foregroundColor: Self.ink, .paragraphStyle: plain]
            insertionPointColor = tint
            // Texto normal que ya está como debe: en un párrafo enorme, repasarlo costaba tanto como escribirlo.
            var same = NSRange()
            if part.length > 0, (textStorage.attributes(at: part.location, longestEffectiveRange: &same, in: part) as NSDictionary).isEqual(base), same == part,
               !all.substring(with: part).split(separator: "\n").contains(where: { NoteText.mark(of: $0) != nil }) { return }
            let hanging = plain.mutableCopy() as! NSMutableParagraphStyle
            (hanging.headIndent, hanging.paragraphSpacing) = (28, 7)
            textStorage.beginEditing()
            textStorage.setAttributes(base, range: part)
            all.enumerateSubstrings(in: part, options: .byParagraphs) { line, range, _, _ in
                guard let line, let mark = NoteText.mark(of: Substring(line)) else { return }
                let head = NSRange(location: range.location, length: 1), rest = NSRange(location: range.location + 2, length: range.length - 2)
                textStorage.addAttribute(.paragraphStyle, value: hanging, range: range)
                // El símbolo sigue en el texto, para Notas y para copiar, pero no se ve: encima va la casilla o el punto.
                textStorage.addAttribute(.foregroundColor, value: NSColor.clear, range: head)
                // Que el texto empiece donde siguen las demás líneas.
                let lead = textStorage.attributedSubstring(from: NSRange(location: range.location, length: 2)).size().width
                textStorage.addAttribute(.kern, value: hanging.headIndent - lead, range: NSRange(location: range.location + 1, length: 1))
                if mark == NoteText.done {
                    textStorage.addAttributes([.foregroundColor: Self.muted, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: rest)
                }
            }
            textStorage.endEditing()
            typingAttributes = base
            if part.length == all.length { needsDisplay = true }
        }

        override func draw(_ dirty: NSRect) {
            super.draw(dirty)
            guard let layoutManager, let textContainer else { return }
            let all = string as NSString, origin = textContainerOrigin
            let glyphs = layoutManager.glyphRange(forBoundingRect: dirty.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer)
            let seen = all.lineRange(for: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
            all.enumerateSubstrings(in: seen, options: .byParagraphs) { line, range, _, _ in
                guard let line, let mark = NoteText.mark(of: Substring(line)), let box = self.boxRect(range.location), box.intersects(dirty) else { return }
                if mark == NoteText.bullet {
                    self.tint.setFill()
                    NSBezierPath(ovalIn: box.insetBy(dx: 6, dy: 6)).fill()
                } else { self.drawBox(box, isDone: mark == NoteText.done) }
            }
        }
        private func drawBox(_ box: NSRect, isDone: Bool) {
            guard isDone else {
                let outline = NSBezierPath(roundedRect: box.insetBy(dx: 0.75, dy: 0.75), xRadius: 5, yRadius: 5)
                outline.lineWidth = 1.7
                Self.muted.setStroke()
                return outline.stroke()
            }
            check.setFill()
            NSBezierPath(roundedRect: box, xRadius: 5.5, yRadius: 5.5).fill()
            let mark = NSBezierPath()
            mark.move(to: NSPoint(x: box.minX + 4.9, y: box.minY + 9.3))
            mark.line(to: NSPoint(x: box.minX + 7.9, y: box.minY + 12.3))
            mark.line(to: NSPoint(x: box.minX + 13.2, y: box.minY + 6.2))
            (mark.lineWidth, mark.lineCapStyle, mark.lineJoinStyle) = (2.2, .round, .round)
            tick.setStroke()
            mark.stroke()
        }
        /// Centrada con las mayúsculas de su línea.
        private func boxRect(_ index: Int) -> NSRect? {
            guard let layoutManager else { return nil }
            let glyph = layoutManager.glyphIndexForCharacter(at: index), line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let baseline = textContainerOrigin.y + line.minY + layoutManager.location(forGlyphAt: glyph).y, side = 18.0
            return NSRect(x: textContainerOrigin.x + line.minX, y: (baseline - NSFont.systemFont(ofSize: Self.size).capHeight / 2 - side / 2).rounded(), width: side, height: side)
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

        /// El texto pondría su barra también encima de las casillas y de los menús.
        override func cursorUpdate(with event: NSEvent) { host?.point(event) }
        override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); host?.point(event) }
        private var host: EdgeNotes.NoteHost? { sequence(first: self as NSView, next: \.superview).lazy.compactMap { $0 as? EdgeNotes.NoteHost }.first }
        func isOnBox(_ place: NSPoint) -> Bool { isEditable && box(at: convert(place, from: nil)) != nil }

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
            guard all.length > 0 else { return nil }
            let near = characterIndexForInsertion(at: point), line = all.lineRange(for: NSRange(location: min(near, all.length - 1), length: 0))
            guard line.length > 0, "☐☑".contains(all.substring(with: NSRange(location: line.location, length: 1))) else { return nil }
            return boxRect(line.location)?.insetBy(dx: -4, dy: -4).contains(point) == true ? line.location : nil
        }
    }
}
