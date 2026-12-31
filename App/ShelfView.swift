import AppKit
import QuickLookThumbnailing
import SwiftUI

/// La tarjeta del bolsillo: miniaturas que se arrastran a donde hagan falta.
struct ShelfView: View {
    static let size = CGSize(width: 340, height: 350)

    @Environment(\.theme) private var theme
    let store: ShelfStore
    let model: EdgeNotes.Model
    let pin: () -> Void
    let close: () -> Void
    /// Verdadero al empezar a sacar algo y falso al soltarlo.
    let dragging: (Bool) -> Void
    /// Verdadero al empezar un recuadro y falso al terminarlo.
    let sweeping: (Bool) -> Void
    @State private var pointed: ShelfItem.ID?
    @State private var selection = ShelfSelection()
    @State private var sweep = SweepBox.Model()
    @State private var cellHeight = 0.0
    /// Una respuesta a lo último que se hizo, en el pie, hasta que se haga otra cosa.
    @State private var notice: String?
    @State private var floor = ShelfFloor.Handle()
    /// Al que se ha llegado con las flechas, para que se vea.
    @State private var reached: ShelfItem.ID?
    fileprivate static let columns = 3, gap = 8.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            header
            grid
            footer
        }
        .padding(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.isOnCard, true)
        .background(theme.card, in: shape).contrastBorder(shape)
        .overlay { if model.isReceiving { shape.strokeBorder(theme.accent, lineWidth: 2) } }
        .frame(width: Self.size.width, height: Self.size.height)
        .onChange(of: selection) { notice = nil }
        .onChange(of: pointed) { notice = nil }
        .onChange(of: store.items.map(\.id)) { if notice != nil { notice = nil } }
        .onChange(of: store.arrivals) {
            guard store.repeated > 0 else { return }
            say(store.repeated == 1 ? String(localized: "Ya estaba: ahora va primero") : String(localized: "\(store.repeated) ya estaban: ahora van primero"))
        }
    }

    private func say(_ text: String) {
        // Después de los cambios que la borrarían.
        Task {
            notice = text
            AccessibilityNotification.Announcement(text).post()
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(systemName: "tray.full").foregroundStyle(theme.accent).accessibilityHidden(true)
            Text("Bolsillo").lettering(.section).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button(model.isPinned ? "Soltar" : "Dejar a la vista", systemImage: model.isPinned ? "pin.fill" : "pin", action: pin)
                    .contentTransition(.symbolEffect(.replace)).animation(.snappy(duration: 0.25), value: model.isPinned)
                    .help(model.isPinned ? "Soltar" : "Dejar a la vista")
                Menu {
                    let lost = store.items.filter { $0.state != .here }
                    if !lost.isEmpty && lost.count < store.items.count { Button("Quitar los que no están") { store.remove(Set(lost.map(\.id))) } }
                    Button("Vaciar el bolsillo") { store.remove(Set(store.items.map(\.id))) }.disabled(store.items.isEmpty)
                    Text("Los archivos se quedan donde están.")
                } label: { Label("Más opciones", systemImage: "ellipsis") }
                    .menuStyle(.button).menuIndicator(.hidden)
                Button("Cerrar tarjeta", systemImage: "xmark", action: close).help("Cerrar tarjeta")
            }
            .modifier(ButtonGroup())
        }
        .buttonStyle(IconStyle())
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray.and.arrow.down").font(.system(size: 30)).foregroundStyle(theme.accent).accessibilityHidden(true)
            Text(model.isReceiving ? "Suelta aquí" : "Arrastra archivos hasta aquí").lettering(.strong)
            Text("O llévalos al borde de la pantalla y se abre solo. Siguen en su carpeta hasta que los saques.").foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.trailing, 6)
    }

    private var grid: some View {
        GeometryReader { area in
            ScrollViewReader { reader in ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: Self.columns), spacing: Self.gap) {
                    ForEach(store.items) { item in
                        ShelfCell(item: item, isPointed: pointed == item.id, isSelected: selection.ids.contains(item.id), drag: { source(item) }, remove: { store.remove([item.id]) })
                            .equatable()
                            .onHover { isIn in if isIn { pointed = item.id } else if pointed == item.id { pointed = nil } }
                            .onGeometryChange(for: Double.self) { $0.size.height } action: { cellHeight = $0 }
                    }
                }
                .padding(.trailing, 6)
                // El suelo llega hasta abajo: el recuadro puede empezar en cualquier hueco.
                .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top).id("suelo")
                .background { ShelfFloor(handle: floor, actions: ground(width: area.size.width - 6)) }
                .overlay(alignment: .topLeading) {
                    SweepBox(model: sweep)
                }
            }
            .scrollIndicators(.automatic)
            // Los que llegan van arriba: que se vean.
            .onChange(of: store.arrivals) { reader.scrollTo("suelo", anchor: .top) }
            .onChange(of: reached) { if let reached { reader.scrollTo(reached) } }
            }
        }
        // El suelo sigue aunque no quede nada: es quien atiende ⌘Z.
        .overlay { if store.items.isEmpty { empty.allowsHitTesting(false) } }
        .frame(maxHeight: .infinity)
    }

    private var order: [ShelfItem.ID] { store.items.map(\.id) }
    private var chosen: [ShelfItem] { store.items.filter { selection.ids.contains($0.id) } }
    /// Con varios elegidos, lo que se haga con uno de ellos va para todos.
    private func targets(_ item: ShelfItem) -> [ShelfItem.ID] { selection.ids.contains(item.id) ? chosen.map(\.id) : [item.id] }

    private func ground(width: Double) -> ShelfFloor.Actions {
        .init(start: { selection.startSweep(adding: $0) }, sweep: { rect, command in
            if sweep.rect == nil { sweeping(true) }
            sweep.rect = rect
            let all = order
            var next = selection
            let cell = CGSize(width: (width - Self.gap * Double(Self.columns - 1)) / Double(Self.columns), height: cellHeight)
            next.sweep(Set(ShelfSelection.touched(by: rect, count: all.count, columns: Self.columns, cell: cell, gap: Self.gap).map { all[$0] }), command: command)
            if next != selection { selection = next }
        }, end: {
            guard sweep.rect != nil else { return }
            sweep.rect = nil
            sweeping(false)
        }, all: { selection.all(order) }, remove: { store.remove(selection.ids) }, clear: {
            guard !chosen.isEmpty else { return false }
            selection.clear()
            return true
        }, copy: { copy(chosen.isEmpty ? order : chosen.map(\.id)) }, undo: { store.undo() }, paste: paste, open: { open(chosen.map(\.id)) }, step: { step, extends in
            reached = selection.step(step, in: order, columns: Self.columns, extends: extends)
        })
    }

    private func source(_ item: ShelfItem) -> DragArea.Actions {
        .init(items: { store.ready(targets(item)) }, dragging: dragged, taken: taken, press: { command, shift in
            floor.focus()
            selection.press(item.id, in: order, command: command, shift: shift)
        }, release: { selection.release(item.id) }, isSelected: { selection.ids.contains(item.id) },
              open: { open(targets(item)) }, show: { show(item) }, copy: { copy(targets(item)) }, remove: { store.remove(Set(targets(item))) }, lost: { Task { await store.locate() } }, isHere: item.state == .here)
    }
    private func dragged(_ isStarting: Bool) {
        dragging(isStarting)
        if !isStarting { store.locateSoon() }
    }
    /// Cancelar el arrastre no quita nada: solo cuenta lo que llegó a otro sitio.
    private func taken(_ ids: Set<ShelfItem.ID>) { if Utilities.shared.shelfForgets { store.remove(ids) } }
    /// Para llevarlos sin arrastrar: se pegan en Finder, en un correo o en un chat. Siguen en el bolsillo.
    private func copy(_ ids: [ShelfItem.ID]) {
        let ready = store.ready(ids)
        guard !ready.isEmpty else { return NSSound.beep() }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(ready.map { $0.url as NSURL })
        say(ready.count == 1 ? String(localized: "Copiado: pégalo donde quieras") : String(localized: "\(ready.count) copiados: pégalos donde quieras"))
    }
    /// Archivos copiados en Finder. Siguen donde estaban, igual que al arrastrarlos.
    private func paste() {
        let urls = NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else {
            NSSound.beep()
            return say(String(localized: "No hay archivos copiados"))
        }
        Task { await store.add(urls) }
    }
    private func open(_ ids: [ShelfItem.ID]) {
        guard !ids.isEmpty else { return }
        let ready = store.ready(ids)
        if ready.isEmpty { NSSound.beep() }
        for item in ready { NSWorkspace.shared.open(item.url) }
    }
    private func show(_ item: ShelfItem) {
        let ready = store.ready(targets(item))
        if ready.isEmpty { NSSound.beep() } else { NSWorkspace.shared.activateFileViewerSelecting(ready.map(\.url)) }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(status).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            if !store.removed.isEmpty {
                Button("Deshacer") { store.undo() }.buttonStyle(PillStyle()).help("Deshacer (⌘Z)")
            }
            let isSome = !chosen.isEmpty, here = (isSome ? chosen : store.items).filter { $0.state == .here }
            if isSome ? !here.isEmpty : here.count > 1 {
                let hint = String(localized: "Arrástralos fuera, o usa ⌘C")
                pill(Label(isSome || here.count < store.items.count ? "Sacar \(here.count)" : "Sacar todos", systemImage: "square.stack.3d.up"))
                    .overlay { DragArea(actions: .init(items: { store.ready(here.map(\.id)) }, dragging: dragged, taken: taken, release: { say(hint) }, isHandle: true), help: hint) }
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityHint("Los copia, para pegarlos donde quieras").accessibilityAction { copy(here.map(\.id)) }
            }
        }
        .frame(height: 32)
    }

    private func pill(_ content: some View) -> some View {
        content.lettering(.strong).lineLimit(1).fixedSize().padding(.horizontal, 12).frame(height: 28).background(theme.chip, in: .rect(cornerRadius: 11, style: .continuous))
    }
    private struct PillStyle: ButtonStyle {
        @Environment(\.theme) private var theme
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.lettering(.strong).lineLimit(1).fixedSize().padding(.horizontal, 12).frame(height: 28)
                .background(theme.chip, in: .rect(cornerRadius: 11, style: .continuous)).contentShape(.rect).opacity(configuration.isPressed ? 0.6 : 1)
        }
    }

    /// Con el puntero encima de uno, dónde está ahora.
    private var status: String {
        if model.isReceiving, !store.items.isEmpty { return String(localized: "Suelta aquí") }
        if let notice { return notice }
        let count = chosen.count
        if count > 1 { return counted(String(localized: "\(count) seleccionados"), chosen) }
        if let item = store.items.first(where: { $0.id == pointed }) {
            switch item.state {
            case .here: return String(localized: "En \(FileManager.default.displayName(atPath: item.url.deletingLastPathComponent().path))")
            case .trashed: return String(localized: "Está en la papelera")
            case .missing: return String(localized: "Ya no se encuentra")
            }
        }
        if count == 1 { return String(localized: "1 seleccionado") }
        return store.items.isEmpty ? "" : counted(store.items.count == 1 ? String(localized: "1 elemento") : String(localized: "\(store.items.count) elementos"), store.items)
    }
    private func counted(_ text: String, _ items: [ShelfItem]) -> String {
        let lost = items.count { $0.state != .here }
        return lost == 0 ? text : lost == 1 ? String(localized: "\(text), falta 1") : String(localized: "\(text), faltan \(lost)")
    }
}

/// Aparte, para que mover el ratón redibuje solo el recuadro y no la cuadrícula.
private struct SweepBox: View {
    @MainActor @Observable final class Model { var rect: CGRect? }
    @Environment(\.theme) private var theme
    let model: Model

    var body: some View {
        if let rect = model.rect {
            RoundedRectangle(cornerRadius: 3).fill(theme.accent.opacity(0.18)).strokeBorder(theme.accent, lineWidth: 1)
                .frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY).allowsHitTesting(false)
        }
    }
}

/// Se redibuja solo si cambia lo que enseña: las acciones leen siempre lo último.
private struct ShelfCell: View, @MainActor Equatable {
    static func == (one: Self, other: Self) -> Bool { one.item == other.item && one.isPointed == other.isPointed && one.isSelected == other.isSelected }

    @Environment(\.theme) private var theme
    let item: ShelfItem
    let isPointed: Bool, isSelected: Bool
    let drag: () -> DragArea.Actions
    let remove: () -> Void
    @State private var picture: NSImage?
    /// Una miniatura del contenido, y no un icono: lleva borde, para que un papel blanco no se pierda en claro.
    @State private var isThumbnail = false

    var body: some View {
        let actions = drag()
        VStack(spacing: 5) {
            Group {
                if let picture { Image(nsImage: picture).resizable().scaledToFit().overlay { if isThumbnail { Rectangle().strokeBorder(Palette.ink.opacity(0.18), lineWidth: 1) } } } else { Color.clear }
            }
            .frame(width: 58, height: 50).opacity(item.state == .here ? 1 : 0.35)
            Text(item.name).lettering(.caption).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(item.state == .here ? Palette.ink : Palette.muted)
        }
        .padding(EdgeInsets(top: 9, leading: 6, bottom: 7, trailing: 6)).frame(maxWidth: .infinity)
        .background(isPointed || isSelected ? theme.glow : theme.chip, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay { if isSelected { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.accent, lineWidth: 2) } }
        .overlay { DragArea(actions: actions, picture: picture, help: "\(item.name)\n\((item.path as NSString).deletingLastPathComponent.replacing(NSHomeDirectory(), with: "~", maxReplacements: 1))") }
        .overlay(alignment: .topLeading) {
            if item.state != .here {
                Image(systemName: item.state == .trashed ? "trash" : "questionmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.cautionIcon).padding(8).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isPointed {
                Button(action: remove) {
                    Label("Quitar del bolsillo", systemImage: "xmark.circle.fill").labelStyle(.iconOnly).font(.system(size: 15)).foregroundStyle(Palette.muted).padding(4).frame(minWidth: 26, minHeight: 26).contentShape(.rect)
                }
                .buttonStyle(.plain).help("Quitar del bolsillo")
            }
        }
        .task(id: "\(item.path)\(item.state)") { (picture, isThumbnail) = await Self.picture(of: item) }
        .accessibilityElement(children: .ignore).accessibilityLabel(item.name)
        .accessibilityValue(item.state == .here ? "" : item.state == .trashed ? String(localized: "Está en la papelera") : String(localized: "Ya no se encuentra"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton).accessibilityAction { actions.open?() }
        .accessibilityAction(named: "Seleccionar") { actions.press?(true, false) }
        .accessibilityAction(named: "Copiar") { actions.copy?() }
        .accessibilityAction(named: "Mostrar en Finder") { actions.show?() }
        .accessibilityAction(named: "Quitar del bolsillo") { remove() }
    }

    /// Del tamaño justo: una foto grande no se carga entera.
    private static func picture(of item: ShelfItem) async -> (NSImage?, Bool) {
        let icon = NSWorkspace.shared.icon(forFile: item.path)
        guard item.state == .here else { return (icon, false) }
        let request = QLThumbnailGenerator.Request(fileAt: item.url, size: CGSize(width: 58, height: 50), scale: 2, representationTypes: .thumbnail)
        guard let found = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return (icon, false) }
        return (found.nsImage, true)
    }
}

/// Lo que se arrastra lo lleva AppKit: SwiftUI solo sabe copiar, y aquí Finder tiene que poder mover.
struct DragArea: NSViewRepresentable {
    struct Actions {
        var items: () -> [ShelfItem]
        var dragging: (Bool) -> Void
        /// Lo que se soltó en un sitio que lo aceptó.
        var taken: (Set<ShelfItem.ID>) -> Void
        /// Con ⌘ y con ⇧.
        var press: ((Bool, Bool) -> Void)?
        var release: (() -> Void)?
        var isSelected: (() -> Bool)?
        var open: (() -> Void)?
        var show: (() -> Void)?
        var copy: (() -> Void)?
        var remove: (() -> Void)?
        /// No había nada que sacar: conviene volver a mirar dónde están.
        var lost: (() -> Void)?
        var isHere = true
        /// Solo sirve para arrastrar: la mano lo dice.
        var isHandle = false
    }
    let actions: Actions
    var picture: NSImage?
    var help: String?

    func makeNSView(context: Context) -> Source { Source() }
    func updateNSView(_ view: Source, context: Context) {
        (view.actions, view.picture) = (actions, picture)
        if view.toolTip != help { view.toolTip = help }
    }

    final class Source: NSView, NSDraggingSource {
        var actions: Actions?
        var picture: NSImage?
        private var start: NSPoint?
        private var held: Set<ShelfItem.ID> = []
        /// Las teclas cuentan al pulsar: al soltar, ⌘ puede haberse levantado un instante antes que el botón.
        private var isPlain = true

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func isAccessibilityElement() -> Bool { false }

        override func mouseDown(with event: NSEvent) {
            start = event.locationInWindow
            isPlain = event.modifierFlags.isDisjoint(with: [.command, .shift])
            actions?.press?(event.modifierFlags.contains(.command), event.modifierFlags.contains(.shift))
        }
        override func mouseUp(with event: NSEvent) {
            // Tras arrastrar ya no hay principio.
            guard start != nil else { return }
            start = nil
            guard isPlain else { return }
            if event.clickCount == 2 { actions?.open?() } else { actions?.release?() }
        }
        override func mouseDragged(with event: NSEvent) {
            guard let from = start, hypot(event.locationInWindow.x - from.x, event.locationInWindow.y - from.y) > 4, let actions else { return }
            start = nil
            let items = actions.items()
            guard !items.isEmpty else {
                actions.lost?()
                return NSSound.beep()
            }
            let place = convert(from, from: nil)
            let pieces = items.map { item in
                let piece = NSDraggingItem(pasteboardWriter: item.url as NSURL), image = items.count == 1 ? picture : nil
                let shown = image ?? NSWorkspace.shared.icon(forFile: item.path), scale = min(56 / max(shown.size.width, shown.size.height, 1), 1)
                let size = NSSize(width: shown.size.width * scale, height: shown.size.height * scale)
                piece.setDraggingFrame(NSRect(x: place.x - size.width / 2, y: place.y - size.height / 2, width: size.width, height: size.height), contents: shown)
                return piece
            }
            held = Set(items.map(\.id))
            actions.dragging(true)
            let session = beginDraggingSession(with: pieces, event: event, source: self)
            session.draggingFormation = .pile
        }

        /// Fuera decide quien lo recibe, como desde Finder: mover en el mismo disco, copiar con ⌥ o en una app.
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? [.copy, .move, .link, .generic] : []
        }
        func draggingSession(_ session: NSDraggingSession, endedAt place: NSPoint, operation: NSDragOperation) {
            if operation != [] { actions?.taken(held) }
            held = []
            actions?.dragging(false)
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            guard let actions, let remove = actions.remove else { return nil }
            if actions.isSelected?() == false { actions.press?(false, false) }
            let menu = NSMenu()
            if actions.isHere {
                if let open = actions.open { menu.addItem(Choice(String(localized: "Abrir"), open)) }
                if let show = actions.show { menu.addItem(Choice(String(localized: "Mostrar en Finder"), show)) }
                if let copy = actions.copy { menu.addItem(Choice(String(localized: "Copiar"), copy)) }
                menu.addItem(.separator())
            }
            menu.addItem(Choice(String(localized: "Quitar del bolsillo"), remove))
            return menu
        }
    }

    private final class Choice: NSMenuItem {
        private let run: () -> Void
        init(_ title: String, _ run: @escaping () -> Void) {
            self.run = run
            super.init(title: title, action: #selector(choose), keyEquivalent: "")
            target = self
        }
        required init(coder: NSCoder) { fatalError("Se crea con init(_:_:)") }
        @objc private func choose() { run() }
    }
}

/// El suelo de la cuadrícula: donde empieza el recuadro de selección, y quien recibe el teclado.
struct ShelfFloor: NSViewRepresentable {
    struct Actions {
        /// Verdadero si suma a lo que había.
        var start: (Bool) -> Void
        /// El recuadro, y si va con ⌘.
        var sweep: (CGRect, Bool) -> Void
        var end: () -> Void
        var all: () -> Void
        var remove: () -> Void
        /// Falso si no había nada elegido.
        var clear: () -> Bool
        var copy: () -> Void
        var undo: () -> Void
        var paste: () -> Void
        var open: () -> Void
        /// Cuántos sitios, y si alarga lo elegido.
        var step: (Int, Bool) -> Void
    }
    @MainActor final class Handle {
        fileprivate weak var view: Ground?
        func focus() { if let view { view.window?.makeFirstResponder(view) } }
    }
    let handle: Handle
    let actions: Actions

    func makeNSView(context: Context) -> Ground { Ground() }
    func updateNSView(_ view: Ground, context: Context) {
        view.actions = actions
        handle.view = view
    }

    final class Ground: NSView {
        fileprivate var actions: Actions?
        private var start: NSPoint?
        private var isSweeping = false
        /// Solo mientras el recuadro está más allá del borde: sigue bajando aunque el ratón no se mueva.
        private var scrolling: Timer?
        private var last: NSEvent?

        /// Con el teclado listo desde el principio. No se lo quita a la app de delante.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { window.makeFirstResponder(self) } else { stopScrolling() }
        }
        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override var focusRingType: NSFocusRingType { get { .none } set {} }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func isAccessibilityElement() -> Bool { false }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
            start = convert(event.locationInWindow, from: nil)
            actions?.start(!event.modifierFlags.isDisjoint(with: [.command, .shift]))
        }
        override func mouseDragged(with event: NSEvent) {
            last = event
            follow(event)
            if isSweeping, !visibleRect.contains(convert(event.locationInWindow, from: nil)) {
                guard scrolling == nil else { return }
                let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { if let self, let last = self.last { self.follow(last) } } }
                RunLoop.main.add(timer, forMode: .common)
                scrolling = timer
            } else { stopScrolling() }
        }
        private func stopScrolling() {
            scrolling?.invalidate()
            (scrolling, last) = (nil, nil)
        }
        private func follow(_ event: NSEvent) {
            guard let start else { return stopScrolling() }
            autoscroll(with: event)
            let now = convert(event.locationInWindow, from: nil)
            guard isSweeping || hypot(now.x - start.x, now.y - start.y) > 3 else { return }
            isSweeping = true
            let rect = CGRect(x: min(start.x, now.x), y: min(start.y, now.y), width: abs(now.x - start.x), height: abs(now.y - start.y))
            actions?.sweep(rect.intersection(bounds), event.modifierFlags.contains(.command))
        }
        override func mouseUp(with event: NSEvent) {
            (start, isSweeping) = (nil, false)
            stopScrolling()
            actions?.end()
        }

        override func keyDown(with event: NSEvent) { interpretKeyEvents([event]) }
        override func selectAll(_ sender: Any?) { actions?.all() }
        @objc func copy(_ sender: Any?) { actions?.copy() }
        @objc func undo(_ sender: Any?) { actions?.undo() }
        @objc func paste(_ sender: Any?) { actions?.paste() }
        override func insertNewline(_ sender: Any?) { actions?.open() }
        override func moveLeft(_ sender: Any?) { actions?.step(-1, false) }
        override func moveRight(_ sender: Any?) { actions?.step(1, false) }
        override func moveUp(_ sender: Any?) { actions?.step(-ShelfView.columns, false) }
        override func moveDown(_ sender: Any?) { actions?.step(ShelfView.columns, false) }
        override func moveLeftAndModifySelection(_ sender: Any?) { actions?.step(-1, true) }
        override func moveRightAndModifySelection(_ sender: Any?) { actions?.step(1, true) }
        override func moveUpAndModifySelection(_ sender: Any?) { actions?.step(-ShelfView.columns, true) }
        override func moveDownAndModifySelection(_ sender: Any?) { actions?.step(ShelfView.columns, true) }
        /// Solo salen del bolsillo: los archivos no se tocan.
        override func deleteBackward(_ sender: Any?) { actions?.remove() }
        override func deleteForward(_ sender: Any?) { actions?.remove() }
        override func cancelOperation(_ sender: Any?) { if actions?.clear() != true { window?.cancelOperation(sender) } }
    }
}
