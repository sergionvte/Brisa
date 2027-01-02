import AppKit
import Carbon.HIToolbox
import SwiftUI

extension Note.Tint {
    var color: Color { Self.colors[self]! }
    /// Se crean una vez, como los del tema: nunca son iguales entre sí, y la nota entera se repasaba a cada letra.
    private static let colors: [Self: Color] = [.amber: .dynamic(0xE59A1F, 0xF2A93B), .blue: .dynamic(0x2F82DE, 0x4C9BEF), .green: .dynamic(0x2E9E63, 0x46B97C),
                                                .pink: .dynamic(0xDB5A86, 0xE8749B), .violet: .dynamic(0x7C5CE0, 0x9A84F0)]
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
extension NoteBook {
    var names: [Note.ID: String] { names(untitled: String(localized: "Nota nueva")) }
}

/// Lo que puede asomar por un borde, de arriba abajo.
enum EdgePart { case notes, shelf, clips }

/// Lo que se ve en el borde y en la barra de la tarjeta, en el mismo orden.
enum EdgeRow: Identifiable {
    /// Con el nombre que la distingue de las que se llaman igual.
    case note(Note, name: String), more, new, shelf, clips

    static func all(_ parts: Set<EdgePart>, _ book: NoteBook) -> [EdgeRow] {
        let hasNotes = parts.contains(.notes), names = hasNotes ? book.names : [:]
        return (hasNotes ? book.onEdge.map { .note($0, name: names[$0.id] ?? "") } + (book.others.isEmpty ? [] : [.more]) + [.new] : []) + (parts.contains(.shelf) ? [.shelf] : []) + (parts.contains(.clips) ? [.clips] : [])
    }
    var id: String {
        switch self {
        case .note(let note, _): "\(note.id)"
        case .more: "more"
        case .new: "new"
        case .shelf: "shelf"
        case .clips: "clips"
        }
    }
    var name: String {
        switch self {
        case .note(_, let name): name
        case .more: String(localized: "Más…")
        case .new: String(localized: "Nueva")
        case .shelf: String(localized: "Bolsillo")
        case .clips: String(localized: "Portapapeles")
        }
    }
    /// Una nota es un punto de su color o su emoji; lo demás, un icono.
    var symbol: String? {
        switch self {
        case .note: nil
        case .more: "ellipsis"
        case .new: "plus"
        case .shelf: "tray"
        case .clips: "clipboard"
        }
    }
    @MainActor var card: EdgeCard.Open? {
        switch self {
        case .note(let note, _): .note(note.id)
        case .more, .new: nil
        case .shelf: .shelf
        case .clips: .clips
        }
    }
}

/// Lo que asoma por un lado de la pantalla: notas, bolsillo y portapapeles, los que estén en él. Hay como mucho uno por lado, y ninguno si no hace falta.
/// En reposo son unas marcas finas y nada las vigila: es macOS quien avisa cuando llega el puntero.
@MainActor final class EdgeNotes {
    @MainActor @Observable final class Model {
        fileprivate(set) var isRevealed = false
        fileprivate(set) var hovered: Int?
        fileprivate(set) var isPinned = false
        /// Todo se refleja: el dibujo, el movimiento y dónde cuenta el puntero.
        let isOnLeft: Bool
        fileprivate(set) var drag: Drag?
        fileprivate(set) var parts: Set<EdgePart> = []
        /// Lo que enseña la tarjeta; nulo si está cerrada.
        fileprivate(set) var card: EdgeCard.Open?
        var isShelfOpen: Bool { card == .shelf }
        /// Se pregunta antes de borrar la nota abierta.
        fileprivate(set) var isDeleting = false
        /// Se elige el color o el emoji de la nota abierta.
        fileprivate(set) var isMarking = false { didSet { if !isMarking { isBrowsing = false } } }
        /// Con la ventana de emojis de macOS a la vista, que puede quedarse con el teclado.
        fileprivate(set) var isBrowsing = false
        /// Hay archivos encima, a punto de soltarse.
        fileprivate(set) var isReceiving = false
        /// Se eligen con el teclado: la elegida lleva aro, que sin puntero hace falta.
        fileprivate(set) var isKeyed = false
        init(isOnLeft: Bool) { self.isOnLeft = isOnLeft }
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

    private static let shut = EdgeTabs.mark, wide = 250.0
    let model: Model
    private let store = NotesStore.shared, shelf = ShelfStore.shared, clips = ClipStore.shared
    private var tabs: NSPanel?
    private var note: NotePanel?
    private var waiting: Task<Void, Never>?
    private var shrinking: Task<Void, Never>?
    /// Se recogen porque el puntero salió: si vuelve antes de que lleguen, salen otra vez.
    private var isLeaving = false
    /// Soltada, camino de su sitio.
    private var isDropping = false
    /// Mientras las pestañas se manejan con el teclado.
    private var keys: KeyPanel?
    /// La última que se abrió, para volver a ella con el atajo.
    private var lastRow = 0
    private var observers: [NSObjectProtocol] = []
    /// Que no se vean sobre una app a pantalla completa.
    var hidesInFullScreen = false { didSet { if hidesInFullScreen != oldValue { followSpace() } } }
    private var isAway = false
    private var settling: Task<Void, Never>?
    private var spaces: NSObjectProtocol?
    private var isOnLeft: Bool { model.isOnLeft }
    private var hasNotes: Bool { model.parts.contains(.notes) }
    private var hasShelf: Bool { model.parts.contains(.shelf) }
    private var hasClips: Bool { model.parts.contains(.clips) }
    /// Las notas son de un solo lado: en el otro no cuentan.
    private var notes: [Note] { hasNotes ? store.book.onEdge : [] }
    private var others: [Note] { hasNotes ? store.book.others : [] }
    private var openID: Note.ID? { hasNotes ? store.openID : nil }

    /// Se está sacando algo del bolsillo: la tarjeta espera aunque se pulse en otra ventana.
    private var isTakingOut = false
    /// Se está eligiendo con el recuadro: salirse de la tarjeta al hacerlo no la cierra.
    private var isSweeping = false
    private var isPointed = false
    /// Por dónde están entrando archivos: por el borde, por la tarjeta o, un instante, por los dos. `near` es que se acercan.
    private enum Door { case near, edge, card }
    private var doors: Set<Door> = []
    /// El bolsillo se ha abierto solo, al acercar archivos: se recoge solo también.
    private var isVisiting = false
    private var approach: DragApproach?
    private var dragWatch: Any?
    /// Aparte de `waiting`: pasar el puntero por las pestañas no debe dejarlo abierto.
    private var visit: Task<Void, Never>?

    init(isOnLeft: Bool) { model = Model(isOnLeft: isOnLeft) }

    /// Cambia lo que asoma por aquí. Sin nada, no queda ni la ventana.
    func show(_ parts: Set<EdgePart>) {
        guard parts != model.parts else { return }
        let hadNotes = hasNotes
        if tabs != nil {
            close()
            removeTabs()
        }
        if hadNotes && !parts.contains(.notes) { store.stop() }
        model.parts = parts
        guard !parts.isEmpty else { return stopWatching() }
        if hasShelf { shelf.load() }
        if hasNotes && !hadNotes {
            store.load()
            store.watchVisits()
            watchNotes()
        }
        Pointer.worksInBackground
        showTabs()
        startWatching()
    }

    private func startWatching() {
        guard observers.isEmpty else { return }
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
    }
    private func stopWatching() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        settling?.cancel()
        spaces.map(NSWorkspace.shared.notificationCenter.removeObserver)
        spaces = nil
    }

    /// Se quitan sobre una app a pantalla completa y vuelven al salir. `.fullScreenNone` no vale: macOS lo pasa por alto en las ventanas
    /// que nacen en un escritorio normal.
    private func followSpace() {
        let goes = hidesInFullScreen && Spaces.isFullScreen()
        guard let tabs, goes != isAway else { return }
        isAway = goes
        if goes {
            visit?.cancel()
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
        let view = EdgeView(rootView: AnyView(EdgeTabs(model: model, store: store, shelf: shelf, open: { [weak self] in self?.open($0) }, add: { [weak self] in self?.add() },
                                                       drag: { [weak self] in self?.drag($0, by: $1) }, drop: { [weak self] in self?.drop() },
                                                       move: { [weak self] in self?.store.move($0, to: $1) }).themed()))
        view.sizingOptions = []
        view.isOnLeft = isOnLeft
        view.pointer = { [weak self] in self?.pointer($0) }
        view.isRevealed = { [weak self] in self.map { $0.model.isRevealed || $0.isLeaving } ?? false }
        if hasShelf { view.drops = drops(at: .edge) }
        panel.contentView = view
        tabs = panel
        place()
        isAway = hidesInFullScreen && Spaces.isFullScreen()
        if !isAway { panel.orderFrontRegardless() }
        if hasShelf { watchDrags() }
    }

    private func removeTabs() {
        releaseKeys()
        dragWatch.map(NSEvent.removeMonitor)
        (dragWatch, approach) = (nil, nil)
        waiting?.cancel()
        shrinking?.cancel()
        (waiting, shrinking, isLeaving) = (nil, nil, false)
        tabs?.orderOut(nil)
        tabs?.contentView = nil
        tabs = nil
        settle()
        (model.isRevealed, model.hovered, model.isReceiving, doors) = (false, nil, false, [])
    }

    func stop() { show([]) }

    /// Cuántas pestañas hay decide el alto del panel.
    private func watchNotes() {
        let count = store.book.notes.count
        withObservationTracking { _ = store.book.notes.count } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.hasNotes else { return }
                // Borrada desde Notas con ella abierta: se cierra como las demás.
                if let id = self.openID, self.store.book[id] == nil { self.close() }
                // Con las pestañas a la vista no se encoge ni se recoloca bajo el puntero; ya lo hará al recogerse.
                let isFewer = self.store.book.notes.count < count
                if !(isFewer && self.model.isRevealed) { self.place() }
                self.watchNotes()
            }
        }
    }

    private var screen: NSScreen? { NSScreen.screens.first }

    private func place(isWide: Bool? = nil) {
        guard let tabs, let area = screen?.visibleFrame else { return }
        let height = EdgeTabs.height(of: rows.count) + 2 * EdgeTabs.air, top = (area.midY + height / 2).rounded(), width = isWide ?? model.isRevealed ? Self.wide : Self.shut
        tabs.setFrame(NSRect(x: isOnLeft ? area.minX : area.maxX - width, y: top - height, width: width, height: height), display: true)
    }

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
            let row = min(max(Int(((y - EdgeTabs.top) / EdgeTabs.step).rounded(.down)), 0), rows.count - 1)
            if model.hovered != row { model.hovered = row }
        }
        if (y != nil) == model.isRevealed {
            waiting?.cancel()
            waiting = nil
        } else if waiting == nil {
            // Un instante de calma: ir a la barra de desplazamiento de una ventana no debe sacarlas. Si se estaban yendo, vuelven ya.
            let delay = y != nil && isLeaving ? 0 : 60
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
        let notes = notes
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
        guard model.drag == nil, let row = row(of: .note(id)) else { return }
        peek(for: 1.6)
        store.move(id, to: row + rows)
    }

    // MARK: Teclado

    /// De arriba abajo, como se ven.
    private var rows: [EdgeRow] { EdgeRow.all(model.parts, store.book) }
    private func row(of card: EdgeCard.Open?) -> Int? { card.flatMap { card in rows.firstIndex { $0.card == card } } }

    /// Con el atajo: salen con una elegida, la última que se abrió. Otra vez, o con una nota sin fijar abierta, se cierra.
    func summon() {
        guard tabs != nil, !isAway else { return NSSound.beep() }
        if keys != nil { return reveal(false) }
        if note != nil, !model.isPinned { return close() }
        guard model.drag == nil else { return }
        waiting?.cancel()
        waiting = nil
        reveal(true)
        // El teclado lo recibe una ventana invisible: al quitarla, macOS lo devuelve a la app que estaba delante sin tocar las pestañas.
        let panel = KeyPanel(contentRect: NSRect(origin: tabs?.frame.origin ?? .zero, size: CGSize(width: 1, height: 1)), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow, panel.ignoresMouseEvents) = (false, .clear, false, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .none)
        panel.title = String(localized: "Notas y bolsillo")
        panel.pressed = { [weak self] in self?.press($0) }
        panel.left = { [weak self] in self?.reveal(false) }
        (keys, model.isKeyed) = (panel, true)
        panel.makeKeyAndOrderFront(nil)
        choose(min(lastRow, rows.count - 1))
    }

    private func press(_ key: KeyPanel.Key) {
        let rows = rows, row = min(max(model.hovered ?? 0, 0), rows.count - 1)
        switch key {
        case .up: choose((row + rows.count - 1) % rows.count)
        case .down: choose((row + 1) % rows.count)
        case .cancel: reveal(false)
        case .open:
            switch rows[row] {
            case .note(let note, _): open(.note(note.id))
            case .new: add()
            case .shelf: open(.shelf)
            case .clips: open(.clips)
            case .more: showOthers(row)
            }
        }
    }

    private func choose(_ row: Int) {
        // Si el puntero se acaba de ir, ya no las recoge: ahora manda el teclado.
        waiting?.cancel()
        waiting = nil
        model.hovered = row
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        let name = if case .shelf = rows[row] { shelf.spoken } else { rows[row].name }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: name, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    private func showOthers(_ row: Int) {
        guard let view = tabs?.contentView else { return }
        let menu = NSMenu(), others = others, names = store.book.names, picker = MenuPicker()
        for (index, note) in others.enumerated() {
            let item = NSMenuItem(title: names[note.id] ?? "", action: #selector(MenuPicker.pick), keyEquivalent: "")
            (item.target, item.tag) = (picker, index)
            menu.addItem(item)
        }
        let top = EdgeTabs.top + Double(row) * EdgeTabs.step
        menu.popUp(positioning: menu.items.first, at: NSPoint(x: 20, y: view.isFlipped ? top : view.bounds.height - top), in: view)
        if let index = picker.chosen, others.indices.contains(index) { open(.note(others[index].id)) }
    }
    private final class MenuPicker: NSObject {
        var chosen: Int?
        @objc func pick(_ item: NSMenuItem) { chosen = item.tag }
    }

    private final class KeyPanel: NSPanel {
        enum Key { case up, down, open, cancel }
        var pressed: ((Key) -> Void)?
        var left: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func resignKey() {
            super.resignKey()
            left?()
        }
        override func keyDown(with event: NSEvent) {
            switch Int(event.keyCode) {
            case kVK_UpArrow: pressed?(.up)
            case kVK_DownArrow: pressed?(.down)
            case kVK_Tab: pressed?(event.modifierFlags.contains(.shift) ? .up : .down)
            // Mantenida desde el atajo no debe abrir nada.
            case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space: if !event.isARepeat { pressed?(.open) }
            case kVK_Escape: pressed?(.cancel)
            default: break
            }
        }
    }

    private func releaseKeys() {
        guard let panel = keys else { return }
        // Primero se olvida: al ocultarse deja de ser la activa y volvería a pasar por aquí.
        (keys, model.isKeyed) = (nil, false)
        (panel.left, panel.pressed) = (nil, nil)
        panel.orderOut(nil)
    }

    private func reveal(_ shows: Bool) {
        if !shows { releaseKeys() }
        guard shows != model.isRevealed else { return }
        shrinking?.cancel()
        isLeaving = false
        if shows {
            if hasNotes { store.glanced() }
            // Primero la ventana y luego las pestañas: a la vez, el cambio de ancho entraba en la animación y cruzaban desde el centro de la pantalla.
            place(isWide: true)
            tabs?.contentView?.layoutSubtreeIfNeeded()
            model.isRevealed = true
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

    // MARK: Bolsillo

    /// macOS solo avisa a una ventana cuando los archivos ya están encima. Para verlos venir se escuchan los arrastres, y solo eso:
    /// una ventana invisible más ancha se quedaría con los clics de lo que hay debajo. Los de la propia Brisa no llegan aquí.
    private func watchDrags() {
        approach = DragApproach(seen: NSPasteboard(name: .drag).changeCount)
        dragWatch = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
            MainActor.assumeIsolated { self?.follow(event) }
        }
    }
    private func follow(_ event: NSEvent) {
        guard let tabs else { return }
        let count = { NSPasteboard(name: .drag).changeCount }
        // Soltar cuenta también a pantalla completa, para no confundir después ese arrastre con uno nuevo.
        if event.type == .leftMouseUp { approach?.released(count: count) } else if !isAway {
            approach?.moved(to: NSEvent.mouseLocation, in: DragApproach.zone(around: tabs.frame, isOnLeft: isOnLeft), gesture: event.eventNumber, count: count) {
                NSPasteboard(name: .drag).availableType(from: [.fileURL]) != nil
            }
        }
        // Al llegar a la pestaña o a la tarjeta ya avisan ellas.
        receive(approach?.isNear == true && doors.subtracting([.near]).isEmpty, at: .near)
    }

    private func drops(at door: Door) -> Drops {
        Drops(entered: { [weak self] in self?.receive($0, at: door) }) { [weak self] urls in
            guard let self else { return }
            receive(false, at: door)
            Task {
                await self.shelf.add(urls)
                // Que se vea que han llegado.
                if self.note == nil { self.open(.shelf, isVisiting: true) }
                if self.isVisiting { return self.linger() }
                guard self.model.isRevealed else { return }
                (self.tabs?.contentView as? EdgeView)?.look()
                self.visit?.cancel()
                self.peek(for: 2)
            }
        }
    }

    /// Al llegar con archivos el bolsillo se abre solo, y si se van sin soltarlos se recoge.
    private func receive(_ isIn: Bool, at door: Door) {
        guard isIn != doors.contains(door) else { return }
        if isIn { doors.insert(door) } else { doors.remove(door) }
        model.isReceiving = !doors.isEmpty
        if isIn {
            if door != .near { doors.remove(.near) }
            visit?.cancel()
            if model.isShelfOpen { return }
            // Una nota fijada se queda donde está: salen las pestañas, con el bolsillo para soltarlos.
            if note != nil {
                waiting?.cancel()
                waiting = nil
                model.hovered = row(of: .shelf)
                return reveal(true)
            }
            // Un instante de calma, por si solo se pasa por ahí.
            visit = Task {
                guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
                open(.shelf, isVisiting: true)
            }
        } else if doors.isEmpty {
            visit?.cancel()
            // Entre el borde y la tarjeta hay un hueco: da tiempo a cruzarlo.
            visit = Task {
                guard (try? await Task.sleep(for: .milliseconds(isVisiting ? 300 : 250))) != nil else { return }
                if isVisiting { leaveAlone() }
                reveal(false)
            }
        }
    }

    /// Tras soltar, macOS no dice dónde está el puntero hasta que se mueve por la tarjeta: hasta entonces se mira.
    private func linger() {
        visit?.cancel()
        visit = Task {
            // Si se soltaron en el borde, el tiempo justo de verlos llegar.
            if !isOverShelf { guard (try? await Task.sleep(for: .milliseconds(900))) != nil else { return } }
            while isOverShelf { guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return } }
            if !Task.isCancelled { leaveAlone() }
        }
    }
    private var isOverShelf: Bool { note?.frame.contains(NSEvent.mouseLocation) == true }

    /// El puntero entra o sale de la tarjeta, se haya abierto como se haya abierto. Con un respiro, por si solo se roza el borde.
    private func point(_ isIn: Bool) {
        guard model.isShelfOpen, doors.isEmpty else { return }
        visit?.cancel()
        if isIn {
            isSweeping = false
            // Al volver a ella, por si alguno se ha movido o borrado.
            if !isPointed { Task { await shelf.locate() } }
            return isPointed = true
        }
        isPointed = false
        visit = Task {
            guard (try? await Task.sleep(for: .milliseconds(150))) != nil, !isOverShelf else { return }
            leaveAlone()
        }
    }
    private func leaveAlone() { if model.isShelfOpen, !model.isPinned, !isTakingOut, !isSweeping { close() } }

    private func takeOut(_ isStarting: Bool) {
        isTakingOut = isStarting
        // Se soltó en otro sitio: la tarjeta ya no pinta nada ahí.
        if !isStarting, !isOverShelf { leaveAlone() }
    }

    // MARK: Tarjeta

    /// Con su atajo; otra vez, la cierra.
    func openClips() {
        guard tabs != nil, !isAway else { return NSSound.beep() }
        open(.clips)
    }

    /// Escribir en otra app pide Accesibilidad, y con el teclado bloqueado no se escribe nada.
    private var canPaste: Bool { AXIsProcessTrusted() && !Utilities.shared.isKeyboardLocked }

    /// Lo copiado va a la app de delante. Mientras la tarjeta tenga el teclado, ⌘V le llegaría a ella: primero se le devuelve a la app.
    private func paste() -> Bool {
        guard canPaste, let note else { return false }
        if model.isPinned { Self.yieldKeyboard(note) } else { close(yieldsKeyboard: true) }
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            Shortcuts.paste()
        }
        return true
    }
    /// macOS solo lo devuelve al quitar la ventana. Vuelve al momento, sin pedirlo.
    private static func yieldKeyboard(_ panel: NSPanel) {
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    private func add() {
        // Primero se deja la que haya: al dejarla se descartan las vacías, y la nueva lo está.
        if note != nil { leave() }
        open(.note(store.add()))
    }

    /// Con la tarjeta a la vista solo cambia lo que enseña: sigue en su sitio, y fijada si lo estaba. Lo que ya se ve, al pedirlo otra vez, se cierra.
    private func open(_ card: EdgeCard.Open, isVisiting: Bool = false) {
        waiting?.cancel()
        waiting = nil
        // Antes de recogerlas, que es cuando se sabe de dónde sale.
        let row = row(of: card)
        reveal(false)
        if model.card == card, note != nil { return close() }
        guard screen != nil else { return }
        if note != nil { leave() }
        (model.card, self.isVisiting) = (card, isVisiting)
        switch card {
        case .note(let id): store.opened(id)
        case .shelf:
            shelf.forgetRemoved()
            Task { await shelf.locate() }
        case .clips:
            clips.refreshPermission()
            clips.look()
        }
        let isNew = note == nil
        if isNew {
            let card = EdgeCard(model: model, store: store, shelf: shelf, clips: clips, actions: .init(
                open: { [weak self] in self?.open($0) }, add: { [weak self] in self?.add() }, move: { [weak self] in self?.move($0, by: $1) },
                pin: { [weak self] in self?.model.isPinned.toggle() }, close: { [weak self] in self?.close() },
                paste: { [weak self] in self?.paste() ?? false }, canPaste: { [weak self] in self?.canPaste ?? false }, askToDelete: { [weak self] in self?.model.isDeleting = $0 },
                dragging: { [weak self] in self?.takeOut($0) }, sweeping: { [weak self] isOn in self.map { $0.isSweeping = isOn || !$0.isOverShelf } }))
            present(AnyView(card.themed()), size: EdgeCard.size, row: row, takesKeyboard: !isVisiting) { [weak self] in
                guard let self else { return }
                if model.isShelfOpen { point(true) } else if openID != nil { store.attended() }
            }
        } else { note?.makeKeyAndOrderFront(nil) }
        // Solo el bolsillo se recoge al salir de él y admite archivos.
        let host = note?.contentView as? NoteHost
        host?.left = card == .shelf ? { [weak self] in self?.point(false) } : nil
        host?.drops = card == .shelf ? drops(at: .card) : nil
        // Una nota nueva empieza por el título; Intro pasa al texto.
        guard case .note(let id) = card, store.book[id]?.content.isBlank == true else { return }
        if isNew { focusTitle() } else {
            // Al cambiar de una a otra, cuando ya se haya dibujado.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(30))
                if self?.model.card == card { self?.focusTitle() }
            }
        }
    }
    private func focusTitle() { if let title = note?.contentView.flatMap(Self.titleField) { note?.makeFirstResponder(title) } }

    /// Se acaba con lo que enseña la tarjeta, sin cerrarla.
    private func leave() {
        visit?.cancel()
        // Lo que se estaba escribiendo se guarda.
        if model.card != nil { note?.makeFirstResponder(nil) }
        model.card = nil
        (model.isDeleting, model.isMarking, model.isReceiving, isTakingOut, isVisiting, isSweeping, isPointed) = (false, false, false, false, false, false, false)
        doors = []
        if openID != nil { store.closed() }
    }

    /// La tarjeta sale de su pestaña y se queda junto al borde.
    @discardableResult private func present(_ view: AnyView, size: CGSize, row: Int?, takesKeyboard: Bool = true, approached: @escaping () -> Void) -> NoteHost? {
        guard let area = screen?.visibleFrame else { return nil }
        let host = NoteHost(rootView: view, approached: approached), panel = NotePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .none)
        panel.isMovableByWindowBackground = true
        // Casi siempre hay otra app delante.
        panel.allowsToolTipsWhenApplicationIsInactive = true
        panel.leave = { [weak self] in if self?.model.isPinned == false, self?.isTakingOut == false, self?.model.isBrowsing == false { self?.close() } }
        panel.cancel = { [weak self] in if self?.model.isMarking == true { self?.model.isMarking = false } else { self?.close() } }
        panel.contentView = host
        let place = NSRect(x: isOnLeft ? area.minX + 18 : area.maxX - size.width - 18, y: (area.midY - size.height / 2).rounded(), width: size.width, height: size.height)
        panel.setFrame(place, display: false)
        panel.alphaValue = 0
        // Dibujada antes de moverse: si no, el principio del movimiento se pierde.
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        note = panel
        // Quien arrastra desde otra app sigue en ella.
        if takesKeyboard { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
        panel.motion = NoteMotion(panel, from: away(from: place, row: row), isOnLeft: isOnLeft)
        panel.motion?.run(to: 1)
        return host
    }

    private func close(yieldsKeyboard: Bool = false) {
        guard let note else { return }
        // Primero se olvida: al ocultarse deja de ser la ventana activa y volvería a pasar por aquí.
        self.note = nil
        model.isPinned = false
        (note.leave, note.cancel, note.ignoresMouseEvents) = (nil, nil, true)
        note.makeFirstResponder(nil)
        // Lo que se va es una foto: la nota ya está guardada, y quizá borrada.
        note.contentView = note.contentView.flatMap(Self.picture)
        if yieldsKeyboard { Self.yieldKeyboard(note) }
        let from = row(of: model.card)
        lastRow = from ?? 0
        leave()
        place()
        note.motion?.leave(to: away(from: note.frame, row: from)) {
            note.orderOut(nil)
            note.contentView = nil
            note.motion = nil
        }
    }

    /// Hacia su pestaña: junto al borde y a la altura donde asoma. Con el movimiento reducido solo aparece y desaparece.
    private func away(from frame: NSRect, row: Int?) -> NSRect {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return frame }
        let tab = tabs.flatMap { tabs in row.map { tabs.frame.maxY - EdgeTabs.top - (Double($0) + 0.5) * EdgeTabs.step } } ?? frame.midY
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
        /// Nunca «mover»: el archivo se queda donde está. Lo que sale del propio bolsillo no vuelve a entrar.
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
        /// Soltados o cancelados: sin esto, con Esc podría quedarse esperándolos.
        override func draggingEnded(_ info: NSDraggingInfo) { if info.draggingSource == nil { drops?.entered(false) } }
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
            let isInside = isOut ? x >= bounds.width - EdgeTabs.width - EdgeTabs.slack && y >= EdgeTabs.air - EdgeTabs.slack && y <= bounds.height - EdgeTabs.air + EdgeTabs.slack
                : x >= bounds.width - EdgeTabs.mark
            let isOnTab = isOut && x >= bounds.width - EdgeTabs.width && EdgeTabs.isTab(at: y, height: bounds.height)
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
        var left: (() -> Void)?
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
            } else {
                window?.enableCursorRects()
                // Se salió con el menú abierto.
                if let window, !window.frame.contains(NSEvent.mouseLocation) { left?() }
            }
        }

        func cursor(at place: NSPoint) -> NSCursor {
            guard !isMenuOpen, let superview else { return .arrow }
            var view = hitTest(superview.convert(place, from: nil))
            while let now = view, now !== self {
                if let editor = now as? NoteEditor.Editor { return editor.isOnBox(place) ? .pointingHand : .iBeam }
                if let source = now as? DragArea.Source { return source.actions?.isHandle == true ? .openHand : .arrow }
                if let field = now as? NSTextField { return field.isEditable ? .iBeam : .arrow }
                view = now.superview
            }
            return .arrow
        }
        func point(_ event: NSEvent) { cursor(at: event.locationInWindow).set() }
        override func cursorUpdate(with event: NSEvent) { point(event) }
        override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); if left != nil { approached() }; point(event) }
        override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); approached(); point(event) }
        override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); NSCursor.arrow.set(); if !isMenuOpen { left?() } }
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
    private var value = 0.0, speed = 0.0, goal = 1.0, response = 0.26
    /// Al irse encoge un poco, desde el valor en que empezó.
    private var shrinksFrom: Double?
    private var link: CADisplayLink?
    private var last: CFTimeInterval?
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
        (shrinksFrom, response, self.done) = (panel.frame.origin == away.origin ? nil : max(value, 0.01), 0.22, done)
        run(to: 0)
    }

    @objc private func step(_ link: CADisplayLink) {
        // Muelle sin rebote, resuelto de forma exacta: va igual a 60 que a 120 Hz.
        // Cuenta el tiempo que ha pasado, no los fotogramas: con el Mac cargado se salta alguno en vez de ir a cámara lenta.
        let time = min(link.targetTimestamp - (last ?? link.timestamp), 0.1), pull = 2 * Double.pi / response
        let gap = value - goal, push = speed + pull * gap, fade = exp(-pull * time)
        value = goal + (gap + push * time) * fade
        speed = (push - pull * (gap + push * time)) * fade
        last = link.targetTimestamp
        if abs(value - goal) < 0.004, abs(speed) < 0.1 { finish() } else { draw() }
    }

    private func finish() {
        link?.invalidate()
        (link, last) = (nil, nil)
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

/// La barra del borde: una sola pieza con un punto por nota, el bolsillo y el portapapeles. El nombre sale al lado al pasar por encima.
struct EdgeTabs: View {
    /// `mark` es lo que asoma en reposo; `air`, el sitio de la sombra por arriba y por abajo.
    static let step = 32.0, pad = 6.0, width = 42.0, mark = 7.0, air = 12.0, top = air + pad
    /// Cuánto puede salirse el puntero sin que cuente como irse.
    static let slack = 4.0
    static func height(of rows: Int) -> Double { Double(rows) * step + 2 * pad }
    static func isTab(at y: Double, height: Double) -> Bool { y >= top && y < height - top }

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: EdgeNotes.Model
    let store: NotesStore
    let shelf: ShelfStore
    let open: (EdgeCard.Open) -> Void
    let add: () -> Void
    let drag: (Note.ID, Double) -> Void
    let drop: () -> Void
    let move: (Note.ID, Int) -> Void

    var body: some View {
        let rows = EdgeRow.all(model.parts, store.book), isOut = model.isRevealed, way = model.isOnLeft ? -1.0 : 1
        ZStack(alignment: side(outer: true)) {
            bar(rows)
                .offset(x: isOut ? 0 : (Self.width - Self.mark) * way)
                // Si el puntero se va a medias, vuelve desde donde esté.
                .animation(reduceMotion ? nil : isOut ? .snappy(duration: 0.28, extraBounce: 0.04) : .smooth(duration: 0.34), value: isOut)
            if isOut, model.drag == nil, let row = model.hovered, rows.indices.contains(row) { name(rows[row], at: row) }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: model.hovered)
        .padding(.vertical, Self.air)
        // Con mínimo cero, para que en reposo quede pegada al borde: el panel es más estrecho que ella.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: side(outer: true))
    }

    private func side(outer: Bool) -> Alignment { model.isOnLeft == outer ? .topLeading : .topTrailing }

    private func bar(_ rows: [EdgeRow]) -> some View {
        let left = model.isOnLeft ? 0.0 : 14, right = model.isOnLeft ? 14.0 : 0, isOut = model.isRevealed
        let shape = UnevenRoundedRectangle(topLeadingRadius: left, bottomLeadingRadius: left, bottomTrailingRadius: right, topTrailingRadius: right, style: .continuous)
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                cell(row, at: index, of: rows)
                    .opacity(isOut ? 1 : 0)
                    .overlay(alignment: model.isOnLeft ? .trailing : .leading) { mark(row).frame(width: Self.mark).opacity(isOut ? 0 : 1) }
                    .frame(width: Self.width, height: Self.step)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isOut)
        // Si una se borra en Notas con la barra a la vista, las demás ocupan su sitio.
        .animation(isOut && !reduceMotion ? .smooth(duration: 0.3) : nil, value: rows.map(\.id))
        .padding(.vertical, Self.pad)
        .background(theme.card, in: shape).contrastBorder(shape)
        .shadow(color: .black.opacity(isOut ? 0.25 : 0), radius: 7, y: 2)
        .geometryGroup()
    }

    @ViewBuilder private func cell(_ row: EdgeRow, at index: Int, of rows: [EdgeRow]) -> some View {
        switch row {
        case .note(let note, let name):
            Button { open(.note(note.id)) } label: { face(row, at: index) }
                .accessibilityActions {
                    if index > 0 { Button("Subir") { move(note.id, index - 1) } }
                    if index < store.book.onEdge.count - 1 { Button("Bajar") { move(note.id, index + 1) } }
                }
                // Un clic la abre; en cuanto se mueve un poco, es arrastrarla.
                .highPriorityGesture(DragGesture(minimumDistance: 5, coordinateSpace: .global).onChanged { drag(note.id, $0.translation.height) }.onEnded { _ in drop() })
                .modifier(Moved(drag: model.drag, id: note.id, index: index))
                .modifier(Named(name: name, isOpen: isOpen(row)))
        case .more:
            OtherNotes(book: store.book, open: open) { face(row, at: index) }.modifier(Named(name: row.name, isOpen: false))
        case .new: Button(action: add) { face(row, at: index) }.modifier(Named(name: row.name, isOpen: false))
        case .shelf: Button { open(.shelf) } label: { face(row, at: index) }.modifier(Named(name: shelf.spoken, isOpen: isOpen(row)))
        case .clips: Button { open(.clips) } label: { face(row, at: index) }.modifier(Named(name: row.name, isOpen: isOpen(row)))
        }
    }
    private func isOpen(_ row: EdgeRow) -> Bool { model.card != nil && row.card == model.card }

    private func face(_ row: EdgeRow, at index: Int) -> some View {
        let isHovered = (model.drag?.start ?? model.hovered) == index, shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return EdgeMark(row: row, isFull: !shelf.items.isEmpty)
            .frame(width: 30, height: 28).background(isHovered ? theme.chip : .clear, in: shape)
            .overlay { if model.isKeyed ? isHovered : isOpen(row) { shape.strokeBorder(theme.accent, lineWidth: 2) } }
            .frame(width: Self.width, height: Self.step).contentShape(.rect)
    }

    /// En reposo: una raya de color por nota, y más corta para lo demás.
    @ViewBuilder private func mark(_ row: EdgeRow) -> some View {
        switch row {
        case .note(let note, _): Capsule().fill(note.tint.color).frame(width: 3, height: 20).animation(.easeOut(duration: 0.25), value: note.tint)
        case .shelf, .clips: Capsule().fill(Palette.muted).frame(width: 3, height: 8)
        // Sin notas, para enseñar dónde están.
        case .new where store.book.notes.isEmpty: Capsule().fill(theme.accent).frame(width: 3, height: 20)
        case .more, .new: EmptyView()
        }
    }

    private func name(_ row: EdgeRow, at index: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous), count = shelf.items.count, isShelf = row.card == .shelf
        return HStack(spacing: 6) {
            Text(isShelf && model.isReceiving ? String(localized: "Suelta aquí") : row.name).lineLimit(1)
            if isShelf, count > 0, !model.isReceiving { Text(verbatim: "\(count)").foregroundStyle(Palette.muted).monospacedDigit() }
        }
        .lettering(.strong).padding(.horizontal, 12).frame(height: 30).background(theme.card, in: shape).contrastBorder(shape).shadow(color: .black.opacity(0.22), radius: 6, y: 2)
        .frame(width: 190, alignment: model.isOnLeft ? .leading : .trailing)
        .padding(model.isOnLeft ? .leading : .trailing, Self.width + 8)
        .offset(y: Self.pad + Double(index) * Self.step + 1)
        .allowsHitTesting(false).accessibilityHidden(true).transition(.opacity)
    }

    private struct Named: ViewModifier {
        let name: String, isOpen: Bool
        func body(content: Content) -> some View { content.buttonStyle(PressStyle()).accessibilityLabel(name).accessibilityAddTraits(isOpen ? .isSelected : []) }
    }
    private struct PressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label.pressable(configuration.isPressed, scale: 0.9) }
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
}

private struct EdgeMark: View {
    let row: EdgeRow, isFull: Bool
    var body: some View {
        if case .note(let note, _) = row {
            if let emoji = note.emoji { Text(verbatim: emoji).font(.system(size: 15)).fixedSize() } else { Circle().fill(note.tint.color).frame(width: 12, height: 12).animation(.easeOut(duration: 0.25), value: note.tint) }
        } else if let symbol = row.symbol {
            Image(systemName: row.card == .shelf && isFull ? "tray.full" : symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(row.card == nil ? Palette.muted : Palette.ink)
        }
    }
}
/// Las que no caben, en un menú.
private struct OtherNotes<Face: View>: View {
    let book: NoteBook, open: (EdgeCard.Open) -> Void
    @ViewBuilder let face: Face
    var body: some View {
        let names = book.names
        Menu { ForEach(book.others) { note in Button(names[note.id] ?? "") { open(.note(note.id)) } } } label: { face }.menuStyle(.button).menuIndicator(.hidden)
    }
}
extension ShelfStore {
    var spoken: String { items.isEmpty ? String(localized: "Bolsillo, vacío") : String(localized: "Bolsillo, \(items.count)") }
}

// MARK: Tarjeta

/// Una sola tarjeta para todo lo del borde. Con la barra de arriba se pasa de una cosa a otra sin volver a él.
struct EdgeCard: View {
    static let size = CGSize(width: 340, height: 540)
    enum Open: Hashable { case note(Note.ID), shelf, clips }
    struct Actions {
        let open: (Open) -> Void, add: () -> Void, move: (Note.ID, Int) -> Void, pin: () -> Void, close: () -> Void, paste: () -> Bool, canPaste: () -> Bool, askToDelete: (Bool) -> Void
        /// Verdadero al empezar a sacar algo o un recuadro en el bolsillo, y falso al terminar.
        let dragging: (Bool) -> Void, sweeping: (Bool) -> Void
    }

    @Environment(\.theme) private var theme
    let model: EdgeNotes.Model
    let store: NotesStore
    let shelf: ShelfStore
    let clips: ClipStore
    let actions: Actions

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                EdgeCardBar(model: model, store: store, shelf: shelf, actions: actions)
                buttons
            }
            Group {
                switch model.card {
                case .note(let id): NoteView(id: id, store: store, model: model, askToDelete: actions.askToDelete, close: actions.close).id(id)
                case .shelf: titled("Bolsillo") { ShelfView(store: shelf, model: model, dragging: actions.dragging, sweeping: actions.sweeping) }
                case .clips: titled("Portapapeles") { ClipsView(store: clips, model: model, close: actions.close, paste: actions.paste, canPaste: actions.canPaste) }
                case nil: Color.clear
                }
            }
            .padding(.leading, 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .top) {
                if model.isMarking, case .note(let id) = model.card, let note = store.book[id] { NoteMarkPicker(note: note, store: store, model: model).transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.15), value: model.isMarking)
        }
        .padding(14)
        .environment(\.isOnCard, true)
        // Lisa y opaca: el cristal de macOS ocupaba unos 6 MB más y obligaba a desenfocar lo de detrás sin parar.
        .background(theme.card, in: shape).contrastBorder(shape)
        .overlay { if model.isShelfOpen, model.isReceiving { shape.strokeBorder(theme.accent, lineWidth: 2) } }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    /// Como el título de una nota.
    private func titled(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).lettering(.section).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            Button(model.isPinned ? "Soltar" : "Dejar a la vista", systemImage: model.isPinned ? "pin.fill" : "pin", action: actions.pin)
                .contentTransition(.symbolEffect(.replace)).animation(.snappy(duration: 0.25), value: model.isPinned)
                .help(model.isPinned ? "Soltar" : "Dejar a la vista")
            Menu { options } label: { Label("Más opciones", systemImage: "ellipsis") }.menuStyle(.button).menuIndicator(.hidden)
            Button("Cerrar tarjeta", systemImage: "xmark", action: actions.close).help("Cerrar tarjeta")
        }
        .modifier(ButtonGroup()).buttonStyle(IconStyle()).fixedSize()
    }

    @ViewBuilder private var options: some View {
        switch model.card {
        case .note(let id): if let note = store.book[id] { options(note) }
        case .shelf:
            let lost = shelf.items.filter { $0.state != .here }
            if !lost.isEmpty && lost.count < shelf.items.count { Button("Quitar los que no están") { shelf.remove(Set(lost.map(\.id))) } }
            Button("Vaciar el bolsillo") { shelf.remove(Set(shelf.items.map(\.id))) }.disabled(shelf.items.isEmpty)
            Text("Los archivos se quedan donde están.")
        case .clips:
            Button("Borrar el historial", action: clips.clear).disabled(clips.items.isEmpty)
            Text("Se borra solo al salir de Brisa.")
        case nil: EmptyView()
        }
    }
    @ViewBuilder private func options(_ note: Note) -> some View {
        Button("Color o emoji…", systemImage: "face.smiling") { model.isMarking = true }
        let edge = store.book.onEdge
        if edge.count > 1, let row = edge.firstIndex(where: { $0.id == note.id }) {
            Button("Subir", systemImage: "arrow.up") { actions.move(note.id, -1) }.disabled(row == 0)
            Button("Bajar", systemImage: "arrow.down") { actions.move(note.id, 1) }.disabled(row == edge.count - 1)
            Divider()
        }
        if note.link != nil { Button("Abrir en Notas") { store.showInNotes(note.id) } }
        Divider()
        Button("Borrar…") { actions.askToDelete(true) }
    }
}

/// Lo mismo que en el borde, en fila. Lo que se está viendo va en una pastilla; su nombre ya es el título de la tarjeta.
private struct EdgeCardBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: EdgeNotes.Model
    let store: NotesStore
    let shelf: ShelfStore
    let actions: EdgeCard.Actions
    @Namespace private var space
    /// Lo que queda junto a los botones, sin el margen de dentro.
    private static let room = EdgeCard.size.width - 28 - 8 - 88 - 6, cell = 26.0

    private var rows: [EdgeRow] {
        var rows = EdgeRow.all(model.parts, store.book)
        // La de «Más…» que se esté viendo también sale, detrás de las demás.
        if case .note(let id) = model.card, let note = store.book[id], !rows.contains(where: { $0.card == model.card }) { rows.insert(.note(note, name: store.book.names[id] ?? ""), at: store.book.onEdge.count) }
        return rows
    }

    var body: some View {
        let rows = rows, cell = min(Self.cell, Self.room / Double(rows.count))
        HStack(spacing: 0) {
            ForEach(rows) { row in
                if row.card == .shelf || row.card == .clips && !model.parts.contains(.shelf) { Spacer(minLength: 0) }
                item(row, width: cell)
            }
        }
        .frame(width: Self.room, height: 26, alignment: .leading).padding(3).background(theme.chip, in: .rect(cornerRadius: 11, style: .continuous))
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: model.card)
    }

    @ViewBuilder private func item(_ row: EdgeRow, width: Double) -> some View {
        let isOpen = row.card != nil && row.card == model.card, name = row.card == .shelf ? shelf.spoken : row.name
        let isMarkable = if case .note = row { isOpen } else { false }
        let face = EdgeMark(row: row, isFull: !shelf.items.isEmpty).frame(width: width, height: 26)
            .background { if isOpen { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.card).matchedGeometryEffect(id: "pastilla", in: space) } }
            .contentShape(.rect)
        Group {
            if case .more = row { OtherNotes(book: store.book, open: actions.open) { face } } else {
                // Lo que ya se ve no se cierra desde aquí: para eso está la cruz. En una nota, se elige con qué se señala.
                Button {
                    if isMarkable { model.isMarking.toggle() } else if let card = row.card { if !isOpen { actions.open(card) } } else { actions.add() }
                } label: { face }
            }
        }
        .buttonStyle(BareStyle()).help(isMarkable ? String(localized: "Cambiar color o emoji") : row.name).accessibilityLabel(name).accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

/// Con qué se señala una nota en el borde: un color o un emoji.
private struct NoteMarkPicker: View {
    private static let emojis = ["📌", "⭐️", "❤️", "✅", "🔥", "💡", "📝", "📚", "💼", "🏠", "🛒", "💰", "✈️", "🎁", "🎸", "🎬", "📷", "🍽️", "☕️", "💪", "🌱", "🐶", "🎮", "💻"]
    @Environment(\.theme) private var theme
    let note: Note
    let store: NotesStore
    let model: EdgeNotes.Model
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack(alignment: .top) {
            // Un clic fuera lo quita.
            Color.clear.contentShape(.rect).onTapGesture { model.isMarking = false }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(Note.Tint.allCases, id: \.self) { tint in
                        cell(isChosen: note.emoji == nil && note.tint == tint) { store.paint(note.id, tint) } face: { Circle().fill(tint.color).frame(width: 16, height: 16) }
                            .help(tint.name).accessibilityLabel(tint.name)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 4), count: 8), spacing: 4) {
                    ForEach(Self.emojis, id: \.self) { emoji in
                        cell(isChosen: note.emoji == emoji) { store.paint(note.id, emoji: emoji) } face: { Text(verbatim: emoji).font(.system(size: 18)) }
                    }
                }
                HStack(spacing: 8) {
                    TextField("Escribe o pega otro", text: $typed).textFieldStyle(.plain).focused($isTyping)
                        .onChange(of: typed) { _, new in
                            guard let emoji = Note.emoji(in: new) else { return }
                            store.paint(note.id, emoji: emoji)
                            model.isMarking = false
                        }
                    Button("Todos los emojis", systemImage: "face.smiling") {
                        (isTyping, model.isBrowsing) = (true, true)
                        // Escribe donde esté el cursor, y el campo tarda un instante en tenerlo.
                        Task { NSApp.orderFrontCharacterPalette(nil) }
                    }
                    .help("Todos los emojis").buttonStyle(IconStyle())
                }
                .padding(.leading, 10).background(theme.chip, in: .rect(cornerRadius: 11, style: .continuous))
            }
            .padding(10)
            // La sombra es del fondo: si fuera de todo, la tendría también cada emoji.
            .background { shape.fill(theme.card).shadow(color: .black.opacity(0.25), radius: 10, y: 4) }
            .contrastBorder(shape).overlay { shape.strokeBorder(theme.chip, lineWidth: 1).allowsHitTesting(false) }
        }
    }

    private func cell(isChosen: Bool, choose: @escaping () -> Void, @ViewBuilder face: () -> some View) -> some View {
        Button {
            choose()
            model.isMarking = false
        } label: {
            face().frame(width: 32, height: 32).overlay { if isChosen { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.accent, lineWidth: 2) } }.contentShape(.rect)
        }
        .buttonStyle(BareStyle()).accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: Nota

struct NoteView: View {
    @Environment(\.theme) private var theme
    let id: Note.ID
    let store: NotesStore
    let model: EdgeNotes.Model
    let askToDelete: (Bool) -> Void
    let close: () -> Void
    @State private var editor = NoteEditor.Handle()
    @State private var last: Note?

    var body: some View {
        // Si se borra en Notas con la nota abierta, se va con lo último que tenía.
        Group { if let note = store.book[id] ?? last { page(note) } }
            .onChange(of: store.book[id], initial: true) { _, new in if let new { last = new } }
    }

    private func page(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header(note)
            if note.isReadOnly {
                Notice(note.link?.isUnclear == true && !NotesBoxes.isAllowed ? String(localized: "Para editar aquí notas con listas, fotos o tablas, Brisa necesita el permiso de Accesibilidad.")
                       : String(localized: "Tiene algo que Brisa no puede cambiar sin estropearlo. Aquí solo se lee."), action: String(localized: "Abrir")) { store.showInNotes(id) }
            }
            NoteEditor(text: note.content.text, runs: note.content.runs, canFormat: note.canFormat, isEditable: !note.isReadOnly, startsHere: !note.content.isBlank, tint: note.tint.color, check: theme.accent, tick: theme.onAccent, handle: editor, openObject: { store.showInNotes(id) }) { text, runs in store.edit(id) { ($0.text, $0.runs) = (text, runs) } }
            ZStack {
                if model.isDeleting { deleting(note).transition(.opacity) } else { footer(note).transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.15), value: model.isDeleting)
        }
    }

    private func header(_ note: Note) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            TextField("Título", text: Binding { note.content.title } set: { new in store.edit(id) { $0.title = new } })
                .textFieldStyle(.plain).lettering(.section).disabled(note.isReadOnly).onSubmit { editor.focus() }
            // Hay otra con el mismo título. Solo se enseña: no se escribe en la nota.
            if !note.content.title.allSatisfy(\.isWhitespace), let number = store.book.numbers[id] { Text(verbatim: "#\(number)").lettering(.strong).foregroundStyle(Palette.muted) }
        }
    }

    private func footer(_ note: Note) -> some View {
        HStack(spacing: 8) {
            Text(status(note)).help(store.isUnsaved ? "El disco puede estar lleno o su carpeta, protegida. Brisa lo volverá a intentar." : "").contentTransition(.opacity).animation(.easeOut(duration: 0.2), value: status(note)).lettering(.caption).foregroundStyle(store.isUnsaved ? Palette.danger : Palette.muted).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if note.canFormat {
                HStack(spacing: 0) {
                    if isEmptied(note) { Button("Borrar…", systemImage: "trash") { askToDelete(true) }.help("Borrarla también en Notas") }
                    Menu {
                        Button("Negrita", systemImage: "bold") { editor.toggle(.bold) }.keyboardShortcut("b")
                        Button("Cursiva", systemImage: "italic") { editor.toggle(.italic) }.keyboardShortcut("i")
                        Button("Subrayado", systemImage: "underline") { editor.toggle(.underline) }.keyboardShortcut("u")
                        Button("Tachado", systemImage: "strikethrough") { editor.toggle(.strike) }
                        Button("Ancho fijo", systemImage: "chevron.left.forwardslash.chevron.right") { editor.toggle(.mono) }
                        Divider()
                        Button("Título", systemImage: "textformat.size.larger") { editor.toggle(.title) }
                        Button("Encabezado", systemImage: "textformat.size") { editor.toggle(.heading) }
                    } label: { Label("Formato", systemImage: "textformat") }
                        .menuStyle(.button).menuIndicator(.hidden).help("Formato")
                    Menu {
                        Button("Lista con viñetas", systemImage: "list.bullet") { editor.toggle(NoteText.bullet) }
                        Button("Lista con guiones", systemImage: "list.dash") { editor.toggle(NoteText.dash) }
                        Button("Lista numerada", systemImage: "list.number") { editor.toggle(NoteText.number) }
                        if NoteText.hasBoxes(note.content.text) {
                            Divider()
                            Button("Marcar o desmarcar la casilla", systemImage: "checkmark.square") { editor.check() }.keyboardShortcut("u", modifiers: [.command, .shift])
                        }
                    } label: { Label("Lista", systemImage: "list.bullet") }
                        .menuStyle(.button).menuIndicator(.hidden).help("Lista")
                    Button("Casilla", systemImage: "checkmark.square") { editor.toggle(NoteText.open) }.help("Casilla")
                }
                .modifier(ButtonGroup())
            } else if !note.isReadOnly {
                Text("Formato, en Notas").lettering(.caption).foregroundStyle(Palette.muted)
                    .help("Tiene fotos, tablas o un formato que solo Notas sabe cambiar. El texto se puede editar aquí.")
            }
        }
        .buttonStyle(IconStyle()).frame(height: 32)
    }

    /// Vaciar una nota no la vacía en Notas: podría ser un descuido.
    private func isEmptied(_ note: Note) -> Bool { store.isSyncing && note.link != nil && !note.isReadOnly && note.content.isBlank }

    private func status(_ note: Note) -> String {
        if store.isUnsaved { return String(localized: "No se ha podido guardar") }
        guard store.isSyncing else { return String(localized: "Solo en este Mac") }
        if isEmptied(note) { return String(localized: "En Notas sigue igual") }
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
            Button("Cancelar") { askToDelete(false) }.buttonStyle(.pill)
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

private extension NSAttributedString.Key {
    /// El formato que se guarda. Lo demás (letra, colores, sangría) sale de él.
    static let noteStyle = NSAttributedString.Key("noteStyle")
}

/// El editor de macOS, que ya trae corrector, dictado y deshacer. Solo existe con la nota abierta.
struct NoteEditor: NSViewRepresentable {
    @MainActor final class Handle {
        fileprivate weak var view: Editor?
        func toggle(_ mark: String) { view?.toggle(mark) }
        func toggle(_ mark: NoteStyle.Marks) { view?.toggle(mark) }
        func toggle(_ size: NoteStyle.Size) { view?.toggle(size) }
        func check() { view?.checkBoxes() }
        func focus() { if let view { view.window?.makeFirstResponder(view) } }
    }
    let text: String
    let runs: [NoteRun]
    let canFormat: Bool
    let isEditable: Bool
    /// Si el cursor empieza aquí al abrir la nota.
    let startsHere: Bool
    /// De SwiftUI, que sí se pueden comparar: `NSColor(color)` da uno distinto cada vez.
    let tint: Color, check: Color, tick: Color
    let handle: Handle
    let openObject: () -> Void
    let changed: (String, [NoteRun]) -> Void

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
        // El formato lo pone Brisa; lo pegado entra siempre sin el suyo.
        (view.isRichText, view.importsGraphics, view.allowsUndo, view.drawsBackground, view.usesFontPanel) = (true, false, true, false, false)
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
        (context.coordinator.changed, context.coordinator.openObject) = (changed, openObject)
        if let view = scroll.documentView as? Editor { update(view) }
    }
    private func update(_ view: Editor) {
        if view.isEditable != isEditable { view.isEditable = isEditable }
        view.canFormat = canFormat
        let colors = [tint, check, tick], isRecolored = view.colors != colors
        if isRecolored { (view.colors, view.tint, view.check, view.tick) = (colors, NSColor(tint), NSColor(check), NSColor(tick)) }
        // Mientras se compone un acento el texto todavía no es definitivo.
        if view.shown != text || view.runs != runs, !view.hasMarkedText() {
            let selection = view.selectedRange(), length = (text as NSString).length, isSameText = view.shown == text
            view.show(text, runs)
            view.undoManager?.removeAllActions(withTarget: view.textStorage as Any)
            view.setSelectedRange(NSRange(location: min(selection.location, length), length: isSameText ? selection.length : 0))
        } else if isRecolored { view.restyle() }
    }
    func makeCoordinator() -> Coordinator { Coordinator(changed: changed, openObject: openObject) }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var changed: (String, [NoteRun]) -> Void
        var openObject: () -> Void
        init(changed: @escaping (String, [NoteRun]) -> Void, openObject: @escaping () -> Void) { (self.changed, self.openObject) = (changed, openObject) }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? Editor else { return }
            view.restyleEdited()
            guard !view.hasMarkedText() else { return }
            // El texto que da AppKit es lento de comparar, y se compara varias veces por letra: se pasa a uno de Swift.
            view.shown = view.string
            view.shown.makeContiguousUTF8()
            view.runs = view.readRuns()
            changed(view.shown, view.runs)
        }
        func textViewDidChangeSelection(_ notification: Notification) { (notification.object as? Editor)?.selectionChanged() }
        /// El cursor nunca se queda dentro de la marca de una lista, que no se ve: pasa al texto o, si iba hacia atrás, a la línea de arriba.
        func textView(_ view: NSTextView, willChangeSelectionFromCharacterRange old: NSRange, toCharacterRange new: NSRange) -> NSRange {
            // Se mira sin copiar: `string` copia la nota entera, y esto pasa a cada letra.
            guard new.length == 0, !view.hasMarkedText(), let all = view.textStorage?.mutableString else { return new }
            let line = all.lineRange(for: NSRange(location: min(new.location, all.length), length: 0))
            guard let lead = NoteText.lead(of: Substring(all.substring(with: line))), new.location < line.location + lead.length else { return new }
            let start = line.location + lead.length, isBack = old.length == 0 && old.location == start && new.location == start - 1
            return NSRange(location: isBack && line.location > 0 ? line.location - 1 : start, length: 0)
        }
        /// Las fotos y las tablas se quedan donde están: al borrarlas aquí se perderían en Notas.
        func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString new: String?) -> Bool {
            guard let new else { return true }
            let object = String(NoteText.object)
            guard !new.contains(object), !(view.string as NSString).substring(with: range).contains(object) else {
                NSSound.beep()
                return false
            }
            return true
        }
        func textView(_ view: NSTextView, clickedOnLink link: Any, at index: Int) -> Bool {
            // Solo páginas y correos: una nota compartida puede traer cualquier cosa.
            guard let url = link as? URL, ["http", "https", "mailto", "tel"].contains(url.scheme?.lowercased()) else { return true }
            return !NSWorkspace.shared.open(url)
        }
        func textView(_ view: NSTextView, clickedOn cell: any NSTextAttachmentCellProtocol, in frame: NSRect, at index: Int) { openObject() }
    }

    @MainActor final class Editor: NSTextView, @preconcurrency NSTextStorageDelegate {
        var tint = NSColor.controlAccentColor
        /// La casilla marcada, igual que en el resto de Brisa.
        var check = NSColor.controlAccentColor, tick = NSColor.white
        var colors: [Color] = []
        var canFormat = true
        /// Lo mismo que `string`, listo para comparar, y su formato.
        var shown = "", runs: [NoteRun] = []
        /// El formato elegido sin nada seleccionado, para lo siguiente que se escriba.
        private var next: NoteStyle?
        private static let ink = NSColor(Palette.ink), muted = NSColor(Palette.muted), size = 14.5, step = 28.0

        func show(_ text: String, _ runs: [NoteRun]) {
            (string, shown, self.runs, next) = (text, text, runs, nil)
            let length = textStorage?.length ?? 0
            for run in runs where run.end <= length { textStorage?.addAttribute(.noteStyle, value: run.style, range: NSRange(location: run.start, length: run.length)) }
            restyle()
        }
        func readRuns() -> [NoteRun] {
            guard let textStorage else { return [] }
            var all: [NoteRun] = []
            textStorage.enumerateAttribute(.noteStyle, in: NSRange(location: 0, length: textStorage.length)) { value, range, _ in
                if let style = value as? NoteStyle { all.append(.init(start: range.location, length: range.length, style: style)) }
            }
            return all.tidy
        }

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

        private static let base: [NSAttributedString.Key: Any] = {
            let plain = NSMutableParagraphStyle()
            plain.lineSpacing = 3
            return [.font: NSFont.systemFont(ofSize: size), .foregroundColor: ink, .paragraphStyle: plain]
        }()
        private static let titled: NSParagraphStyle = {
            let style = NSMutableParagraphStyle()
            (style.lineSpacing, style.paragraphSpacingBefore, style.paragraphSpacing) = (3, 10, 5)
            return style
        }()
        private static func hanging(_ level: Int) -> NSParagraphStyle {
            let style = NSMutableParagraphStyle()
            (style.lineSpacing, style.headIndent, style.paragraphSpacing, style.defaultTabInterval) = (3, step * Double(level + 1), 7, step)
            style.tabStops = (1...max(level, 1)).map { NSTextTab(textAlignment: .left, location: step * Double($0)) }
            return style
        }

        /// Cómo se ve cada formato.
        private func looks(_ style: NoteStyle) -> [NSAttributedString.Key: Any] {
            var looks: [NSAttributedString.Key: Any] = [.noteStyle: style]
            let size = style.size == .title ? 22 : style.size == .heading ? 18 : Self.size, isBold = style.marks.contains(.bold) || style.size != nil
            var font = style.marks.contains(.mono) ? NSFont.monospacedSystemFont(ofSize: size - 1, weight: isBold ? .bold : .regular) : .systemFont(ofSize: size, weight: isBold ? .bold : .regular)
            if style.marks.contains(.italic) { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
            looks[.font] = font
            if style.marks.contains(.underline) { looks[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            if style.marks.contains(.strike) { looks[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if let color = style.color.flatMap(Self.color) { looks[.foregroundColor] = color }
            if let link = style.link.flatMap(URL.init) { looks[.link] = link }
            if let object = style.object { looks[.attachment] = Self.chip(object) }
            return looks
        }
        /// Los grises se dejan con el color del texto: en oscuro no se leerían.
        private static func color(_ hex: String) -> NSColor? {
            guard hex.hasPrefix("#"), hex.count == 7, let value = Int(hex.dropFirst(), radix: 16) else { return nil }
            let color = NSColor(srgbRed: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
            return color.saturationComponent > 0.15 ? color : nil
        }
        /// Una foto o una tabla: se ve que está y se abre en Notas.
        private static func chip(_ object: NoteStyle.Object) -> NSTextAttachment {
            let text = object == .photo ? String(localized: "Foto o archivo") : String(localized: "Tabla"), symbol = object == .photo ? "photo" : "tablecells"
            let label = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: ink])
            let size = NSSize(width: (label.size().width + 42).rounded(.up), height: 28)
            let picture = NSImage(size: size, flipped: false) { rect in
                muted.withAlphaComponent(0.18).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
                if let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 13, weight: .medium).applying(.init(paletteColors: [ink]))) {
                    icon.draw(in: NSRect(x: 10, y: (rect.height - icon.size.height) / 2, width: icon.size.width, height: icon.size.height))
                }
                label.draw(at: NSPoint(x: 32, y: (rect.height - label.size().height) / 2))
                return true
            }
            picture.accessibilityDescription = text
            let attachment = NSTextAttachment()
            attachment.attachmentCell = NSTextAttachmentCell(imageCell: picture)
            return attachment
        }

        private func restyle(_ part: NSRange) {
            guard let textStorage, !hasMarkedText() else { return }
            edited = nil
            let all = string as NSString
            insertionPointColor = tint
            linkTextAttributes = [.foregroundColor: check, .underlineStyle: NSUnderlineStyle.single.rawValue]
            // Texto normal que ya está como debe: en un párrafo enorme, repasarlo costaba tanto como escribirlo.
            var same = NSRange()
            if part.length > 0, (textStorage.attributes(at: part.location, longestEffectiveRange: &same, in: part) as NSDictionary).isEqual(Self.base), same == part,
               !all.substring(with: part).split(separator: "\n").contains(where: { NoteText.lead(of: $0) != nil }) { return type() }
            var styles: [(NSRange, NoteStyle)] = []
            textStorage.enumerateAttribute(.noteStyle, in: part) { value, range, _ in if let style = value as? NoteStyle { styles.append((range, style)) } }
            textStorage.beginEditing()
            textStorage.setAttributes(Self.base, range: part)
            for (range, style) in styles { textStorage.addAttributes(looks(style), range: range) }
            all.enumerateSubstrings(in: part, options: .byParagraphs) { line, range, _, _ in
                guard let line, let lead = NoteText.lead(of: Substring(line)) else {
                    if range.length > 0, (textStorage.attribute(.noteStyle, at: range.location, effectiveRange: nil) as? NoteStyle)?.size != nil { textStorage.addAttribute(.paragraphStyle, value: Self.titled, range: range) }
                    return
                }
                let start = NSRange(location: range.location, length: lead.length), hanging = Self.hanging(lead.level), side = Self.step * Double(lead.level)
                let head = NSRange(location: range.location + lead.level, length: 1), rest = NSRange(location: NSMaxRange(start), length: range.length - lead.length)
                textStorage.setAttributes(Self.base, range: start)
                textStorage.addAttribute(.paragraphStyle, value: hanging, range: range)
                // El símbolo sigue en el texto, para saber qué lista es, pero no se ve: encima va la casilla, el punto o el número.
                textStorage.addAttribute(.foregroundColor, value: NSColor.clear, range: head)
                // Que el texto empiece donde siguen las demás líneas.
                let width = textStorage.attributedSubstring(from: NSRange(location: head.location, length: 2)).size().width
                textStorage.addAttribute(.kern, value: hanging.headIndent - side - width, range: NSRange(location: head.location + 1, length: 1))
                if lead.mark == NoteText.done { textStorage.addAttributes([.foregroundColor: Self.muted, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: rest) }
            }
            textStorage.endEditing()
            type()
            needsDisplay = true
        }

        // MARK: Formato

        /// Lo que se escriba sigue con el formato de la letra anterior de su línea, o con el elegido.
        private func type() {
            var typing = Self.base
            if let style = next ?? styleBefore, style != .plain { typing.merge(looks(style)) { $1 } }
            typingAttributes = typing
        }
        private var styleBefore: NoteStyle? {
            guard let textStorage else { return nil }
            let all = string as NSString, place = selectedRange().location, line = all.lineRange(for: NSRange(location: place, length: 0))
            let start = line.location + (NoteText.lead(of: Substring(all.substring(with: line)))?.length ?? 0), isInside = place > start
            guard isInside || place < NSMaxRange(line) && place < all.length, var style = textStorage.attribute(.noteStyle, at: isInside ? place - 1 : place, effectiveRange: nil) as? NoteStyle else { return nil }
            (style.link, style.object) = (nil, nil)
            return style
        }
        func selectionChanged() {
            guard !hasMarkedText() else { return }
            next = nil
            type()
        }

        func toggle(_ mark: NoteStyle.Marks) {
            change(in: selectedRange(), isOn: { $0.marks.contains(mark) }) { style, isOn in if isOn { style.marks.insert(mark) } else { style.marks.remove(mark) } }
        }
        /// Los títulos van por líneas enteras.
        func toggle(_ size: NoteStyle.Size) {
            var lines = (string as NSString).lineRange(for: selectedRange())
            if NSMaxRange(lines) > lines.location, (string as NSString).character(at: NSMaxRange(lines) - 1) == 10 { lines.length -= 1 }
            change(in: lines, isOn: { $0.size == size }) { style, isOn in
                style.size = isOn ? size : nil
                if isOn { style.marks.remove(.bold) }
            }
        }
        private func change(in range: NSRange, isOn: (NoteStyle) -> Bool, _ change: (inout NoteStyle, Bool) -> Void) {
            guard isEditable, canFormat, let textStorage else { return }
            defer { window?.makeFirstResponder(self) }
            guard range.length > 0 else {
                var style = next ?? styleBefore ?? .plain
                change(&style, !isOn(style))
                next = style
                return type()
            }
            guard shouldChangeText(in: range, replacementString: nil) else { return }
            var parts: [(NSRange, NoteStyle)] = []
            textStorage.enumerateAttribute(.noteStyle, in: range) { value, part, _ in parts.append((part, value as? NoteStyle ?? .plain)) }
            let turnsOn = !parts.allSatisfy { isOn($0.1) || $0.1.object != nil }
            textStorage.beginEditing()
            for (part, old) in parts where old.object == nil {
                var style = old
                change(&style, turnsOn)
                if style == .plain { textStorage.removeAttribute(.noteStyle, range: part) } else { textStorage.addAttribute(.noteStyle, value: style, range: part) }
            }
            textStorage.endEditing()
            restyle((string as NSString).lineRange(for: range))
            didChangeText()
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
            if event.modifierFlags.intersection([.command, .shift, .option, .control]) == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "u", hasBox {
                checkBoxes()
                return true
            }
            guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command else { return super.performKeyEquivalent(with: event) }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "b": toggle(.bold)
            case "i": toggle(.italic)
            case "u": toggle(.underline)
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
        override var writablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
        /// Lo seleccionado, sin las fotos ni las tablas, que aquí no son texto.
        private var selectedText: String {
            let all = string as NSString
            return selectedRanges.map { all.substring(with: $0.rangeValue) }.joined(separator: "\n").replacing(String(NoteText.object), with: "")
        }
        /// Limitado a texto sin formato, AppKit anunciaba la copia y la dejaba vacía: se escribe aquí.
        override func writeSelection(to pasteboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool { pasteboard.setString(selectedText, forType: .string) }
        /// Sin texto elegido, lo que ya estaba copiado se queda.
        override func copy(_ sender: Any?) { if !selectedText.isEmpty { super.copy(sender) } }
        override func cut(_ sender: Any?) { if !selectedText.isEmpty { super.cut(sender) } }
        /// Al pegar y al soltar: los saltos de línea de otros sistemas pasan a ser los de aquí, y una lista no repite la marca que ya tiene la línea.
        override func readSelection(from pasteboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
            guard type == .string, let text = pasteboard.string(forType: .string) else { return super.readSelection(from: pasteboard, type: type) }
            var new = Note.Content(text: text).withPlainBreaks.text, range = selectedRange()
            let all = string as NSString, line = all.lineRange(for: NSRange(location: range.location, length: 0))
            if let lead = NoteText.lead(of: Substring(all.substring(with: line))), let came = NoteText.lead(of: Substring(new)), range.location == line.location + lead.length {
                let isEmpty = NSMaxRange(range) == NSMaxRange(line) || all.character(at: NSMaxRange(range)) == 10
                // Sin nada escrito manda la marca que se pega; con texto, la que había.
                if isEmpty { range = NSRange(location: line.location, length: NSMaxRange(range) - line.location) } else { new.removeFirst(came.text.count) }
            }
            guard new != text || range != selectedRange() else { return super.readSelection(from: pasteboard, type: type) }
            insertText(new, replacementRange: range)
            return true
        }

        // MARK: Listas

        override func draw(_ dirty: NSRect) {
            super.draw(dirty)
            guard let layoutManager, let textContainer else { return }
            let all = string as NSString, origin = textContainerOrigin
            let glyphs = layoutManager.glyphRange(forBoundingRect: dirty.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer)
            let seen = all.lineRange(for: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
            var last: (level: Int, count: Int)?
            let tint = tint
            all.enumerateSubstrings(in: seen, options: .byParagraphs) { line, range, _, _ in
                guard let line, let lead = NoteText.lead(of: Substring(line)) else { return last = nil }
                // La primera que se ve cuenta las de arriba; las demás siguen desde ella.
                let isNext = last?.level == lead.level && lead.mark == NoteText.number, count = lead.mark != NoteText.number ? 0 : isNext ? last!.count + 1 : self.count(at: range.location, lead)
                last = lead.mark == NoteText.number ? (lead.level, count) : nil
                guard let box = self.boxRect(range.location + lead.level), box.intersects(dirty) else { return }
                switch lead.mark {
                case NoteText.bullet:
                    self.tint.setFill()
                    NSBezierPath(ovalIn: box.insetBy(dx: 6, dy: 6)).fill()
                case NoteText.dash:
                    self.tint.setFill()
                    NSBezierPath(roundedRect: NSRect(x: box.minX + 4, y: box.midY - 1, width: 9, height: 2), xRadius: 1, yRadius: 1).fill()
                case NoteText.number:
                    func label(_ size: Double) -> NSAttributedString { NSAttributedString(string: "\(count).", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold), .foregroundColor: tint]) }
                    // Con tres cifras o más se hace más pequeño, para caber en el margen.
                    let room = Self.step - 2, wide = label(Self.size - 0.5), text = wide.size().width <= room ? wide : label((Self.size - 0.5) * room / wide.size().width), size = text.size()
                    text.draw(at: NSPoint(x: max(box.maxX + 4 - size.width, box.minX), y: box.midY - size.height / 2))
                default: self.drawBox(box, isDone: lead.mark == NoteText.done)
                }
            }
        }
        /// Qué número le toca, contando hacia arriba las de su lista.
        private func count(at start: Int, _ lead: NoteText.Lead) -> Int {
            let all = string as NSString
            var count = 1, place = start
            while place > 0 {
                let line = all.lineRange(for: NSRange(location: place - 1, length: 0))
                guard let above = NoteText.lead(of: Substring(all.substring(with: line))), above.level >= lead.level else { break }
                if above.level == lead.level {
                    guard above.mark == NoteText.number else { break }
                    count += 1
                }
                place = line.location
            }
            return count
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
            return NSRect(x: textContainerOrigin.x + line.minX + layoutManager.location(forGlyphAt: glyph).x, y: (baseline - NSFont.systemFont(ofSize: Self.size).capHeight / 2 - side / 2).rounded(), width: side, height: side)
        }

        private func replace(_ range: NSRange, with new: String, select: NSRange) {
            guard shouldChangeText(in: range, replacementString: new) else { return }
            textStorage?.replaceCharacters(in: range, with: new)
            didChangeText()
            setSelectedRange(select)
        }

        /// Cambia solo el principio de cada línea, para no tocar el formato del resto.
        func toggle(_ mark: String) {
            guard isEditable, canFormat else { return }
            let (start, lines) = chosenLines
            relead(start, zip(lines, NoteText.leads(toggling: mark, in: lines)).map { ($0, $1) })
            window?.makeFirstResponder(self)
        }
        private var chosenLines: (start: Int, lines: [Substring]) {
            let all = string as NSString, range = all.lineRange(for: selectedRange())
            var text = all.substring(with: range)
            if text.hasSuffix("\n") { text.removeLast() }
            return (range.location, text.split(separator: "\n", omittingEmptySubsequences: false))
        }
        private var hasBox: Bool { isEditable && chosenLines.lines.contains { NoteText.isBox(NoteText.lead(of: $0)?.mark) } }
        /// Marca las casillas de las líneas elegidas; si ya lo están todas, las desmarca.
        func checkBoxes() {
            guard hasBox else { return }
            let (start, lines) = chosenLines, leads = lines.map(NoteText.lead)
            let mark = leads.contains { $0?.mark == NoteText.open } ? NoteText.done : NoteText.open
            relead(start, zip(lines, leads).map { line, lead in (line, lead.map { NoteText.isBox($0.mark) ? NoteText.Lead(level: $0.level, mark: mark).text : $0.text } ?? "") })
            window?.makeFirstResponder(self)
        }
        override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
            guard hasBox else { return super.accessibilityCustomActions() }
            return (super.accessibilityCustomActions() ?? []) + [NSAccessibilityCustomAction(name: String(localized: "Marcar o desmarcar la casilla")) { [weak self] in
                self?.checkBoxes()
                return self != nil
            }]
        }

        /// Al principio del texto de una lista, borrar hacia atrás quita la marca entera. Falso si el cursor no está ahí.
        private func dropLead() -> Bool {
            let all = string as NSString, selection = selectedRange(), line = all.lineRange(for: NSRange(location: selection.location, length: 0))
            guard isEditable, selection.length == 0, let lead = NoteText.lead(of: Substring(all.substring(with: line))), selection.location > line.location, selection.location <= line.location + lead.length else { return false }
            replace(NSRange(location: line.location, length: lead.length), with: "", select: NSRange(location: line.location, length: 0))
            return true
        }
        override func deleteBackward(_ sender: Any?) { if !dropLead() { super.deleteBackward(sender) } }
        override func deleteWordBackward(_ sender: Any?) { if !dropLead() { super.deleteWordBackward(sender) } }
        override func deleteToBeginningOfLine(_ sender: Any?) { if !dropLead() { super.deleteToBeginningOfLine(sender) } }
        /// Al unir una línea con la siguiente, la marca de esa no se queda en medio.
        override func deleteForward(_ sender: Any?) {
            let all = string as NSString, place = selectedRange()
            guard isEditable, place.length == 0, place.location < all.length, all.character(at: place.location) == 10,
                  let lead = NoteText.lead(of: Substring(all.substring(with: all.lineRange(for: NSRange(location: place.location + 1, length: 0))))) else { return super.deleteForward(sender) }
            replace(NSRange(location: place.location, length: 1 + lead.length), with: "", select: place)
        }

        /// Un nivel más adentro o más afuera. Falso si ahí no hay ninguna lista.
        private func shift(by step: Int) -> Bool {
            let (start, lines) = chosenLines, leads = lines.map(NoteText.lead)
            // Las casillas de Notas no se pueden meter unas dentro de otras desde aquí.
            guard canFormat, leads.allSatisfy({ $0 != nil && !NoteText.isBox($0?.mark) }) else { return false }
            relead(start, zip(lines, leads).map { line, lead in (line, NoteText.Lead(level: min(max(lead!.level + step, 0), 4), mark: lead!.mark).text) })
            return true
        }
        private func relead(_ start: Int, _ lines: [(Substring, String)]) {
            var place = start, selection = selectedRange()
            let isRange = selection.length > 0
            undoManager?.beginUndoGrouping()
            defer { undoManager?.endUndoGrouping() }
            var hasChanged = false
            for (line, new) in lines {
                let old = NSRange(location: place, length: NoteText.lead(of: line)?.length ?? 0), length = new.utf16.count, moved = length - old.length
                if (string as NSString).substring(with: old) != new, shouldChangeText(in: old, replacementString: new) {
                    textStorage?.replaceCharacters(in: old, with: NSAttributedString(string: new, attributes: Self.base))
                    hasChanged = true
                    if isRange { selection.length = max(selection.length + moved, 0) } else { selection.location = max(selection.location + moved, place + length) }
                }
                place += line.utf16.count + moved + 1
            }
            if isRange { selection = NSRange(location: start, length: max(place - start - 1, 0)) }
            guard hasChanged else { return }
            didChangeText()
            setSelectedRange(NSIntersectionRange(selection, NSRange(location: 0, length: (string as NSString).length + 1)))
        }
        override func insertTab(_ sender: Any?) { if !shift(by: 1) { super.insertTab(sender) } }
        override func insertBacktab(_ sender: Any?) { if !shift(by: -1) { super.insertBacktab(sender) } }

        override func insertNewline(_ sender: Any?) {
            let all = string as NSString, selection = selectedRange(), range = all.lineRange(for: NSRange(location: selection.location, length: 0))
            let line = all.substring(with: range).trimmingCharacters(in: .newlines), lead = NoteText.lead(of: Substring(line))
            // Con el cursor antes del texto de la línea, Intro es solo Intro.
            guard selection.length == 0, selection.location >= range.location + (lead?.length ?? 0) else { return super.insertNewline(sender) }
            switch NoteText.onReturn(Substring(line)) {
            case .plain:
                // Después de un título se sigue con texto normal.
                let isTitle = (next ?? styleBefore)?.size != nil && selection.location == range.location + (line as NSString).length
                super.insertNewline(sender)
                if isTitle {
                    next = .plain
                    type()
                }
            case .endList: replace(NSRange(location: range.location, length: lead?.length ?? 0), with: "", select: NSRange(location: range.location, length: 0))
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
            guard let lead = NoteText.lead(of: Substring(all.substring(with: line))), NoteText.isBox(lead.mark) else { return nil }
            let index = line.location + lead.level
            return boxRect(index)?.insetBy(dx: -4, dy: -4).contains(point) == true ? index : nil
        }
    }
}
