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
    @State private var sweep: CGRect?
    @State private var cellHeight = 0.0
    @State private var floor = ShelfFloor.Handle()
    private static let columns = 3, gap = 8.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            header
            if store.items.isEmpty { empty } else { grid }
            footer
        }
        .padding(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.isOnCard, true)
        .background(theme.card, in: shape).contrastBorder(shape)
        .overlay { if model.isReceiving { shape.strokeBorder(theme.accent, lineWidth: 2) } }
        .frame(width: Self.size.width, height: Self.size.height)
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
                Button("Cerrar", systemImage: "xmark", action: close).help("Cerrar")
            }
            .modifier(ButtonGroup())
        }
        .buttonStyle(IconStyle())
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray.and.arrow.down").font(.system(size: 30)).foregroundStyle(theme.accent).accessibilityHidden(true)
            Text("Arrastra archivos hasta aquí").lettering(.strong)
            Text("Se quedan en su sitio. Luego los sacas a donde quieras.").foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.trailing, 6)
    }

    private var grid: some View {
        GeometryReader { area in
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: Self.columns), spacing: Self.gap) {
                    ForEach(store.items) { item in
                        ShelfCell(item: item, isPointed: pointed == item.id, isSelected: selection.ids.contains(item.id), drag: { source(item) }, remove: { store.remove([item.id]) })
                            .onHover { isIn in if isIn { pointed = item.id } else if pointed == item.id { pointed = nil } }
                            .onGeometryChange(for: Double.self) { $0.size.height } action: { cellHeight = $0 }
                    }
                }
                .padding(.trailing, 6)
                // El suelo llega hasta abajo: el recuadro puede empezar en cualquier hueco.
                .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top)
                .background { ShelfFloor(handle: floor, actions: ground(width: area.size.width - 6)) }
                .overlay(alignment: .topLeading) {
                    if let sweep {
                        RoundedRectangle(cornerRadius: 3).fill(theme.accent.opacity(0.18)).strokeBorder(theme.accent, lineWidth: 1)
                            .frame(width: sweep.width, height: sweep.height).offset(x: sweep.minX, y: sweep.minY).allowsHitTesting(false)
                    }
                }
            }
            .scrollIndicators(.automatic)
        }
        .frame(maxHeight: .infinity)
    }

    private var order: [ShelfItem.ID] { store.items.map(\.id) }
    private var chosen: [ShelfItem] { store.items.filter { selection.ids.contains($0.id) } }
    /// Con varios elegidos, lo que se haga con uno de ellos va para todos.
    private func targets(_ item: ShelfItem) -> [ShelfItem.ID] { selection.ids.contains(item.id) ? chosen.map(\.id) : [item.id] }

    private func ground(width: Double) -> ShelfFloor.Actions {
        .init(start: { selection.startSweep(adding: $0) }, sweep: { rect, command in
            if sweep == nil { sweeping(true) }
            sweep = rect
            let all = order, cell = CGSize(width: (width - Self.gap * Double(Self.columns - 1)) / Double(Self.columns), height: cellHeight)
            selection.sweep(Set(ShelfSelection.touched(by: rect, count: all.count, columns: Self.columns, cell: cell, gap: Self.gap).map { all[$0] }), command: command)
        }, end: {
            guard sweep != nil else { return }
            sweep = nil
            sweeping(false)
        }, all: { selection.all(order) }, remove: { store.remove(selection.ids) }, clear: {
            guard !chosen.isEmpty else { return false }
            selection.clear()
            return true
        })
    }

    private func source(_ item: ShelfItem) -> DragArea.Actions {
        .init(items: { store.ready(targets(item)) }, dragging: dragged, taken: taken, press: { command, shift in
            floor.focus()
            selection.press(item.id, in: order, command: command, shift: shift)
        }, release: { selection.release(item.id) }, isSelected: { selection.ids.contains(item.id) },
              open: { open(item) }, show: { show(item) }, remove: { store.remove(Set(targets(item))) }, isHere: item.state == .here)
    }
    private func dragged(_ isStarting: Bool) {
        dragging(isStarting)
        if !isStarting { store.locateSoon() }
    }
    /// Cancelar el arrastre no quita nada: solo cuenta lo que llegó a otro sitio.
    private func taken(_ ids: Set<ShelfItem.ID>) { if Utilities.shared.shelfForgets { store.remove(ids) } }
    private func open(_ item: ShelfItem) {
        let ready = store.ready(targets(item))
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
            let some = chosen.filter { $0.state == .here }, here = store.items.count { $0.state == .here }, isSome = some.count > 1 && some.count < here
            if here > 1 {
                Label(isSome ? "Sacar \(some.count)" : "Sacar todos", systemImage: "square.stack.3d.up").lettering(.strong)
                    .padding(.horizontal, 12).frame(height: 28).background(theme.chip, in: .rect(cornerRadius: 11, style: .continuous))
                    .overlay { DragArea(actions: .init(items: { store.ready(isSome ? some.map(\.id) : order) }, dragging: dragged, taken: taken)) }
                    .help("Arrástralo para sacarlos todos juntos")
                    .accessibilityElement(children: .combine).accessibilityHint("Arrástralo para sacarlos todos juntos")
            }
        }
        .frame(height: 32)
    }

    /// Con el puntero encima de uno, dónde está ahora.
    private var status: String {
        let count = chosen.count
        if count > 1 { return String(localized: "\(count) seleccionados") }
        if let item = store.items.first(where: { $0.id == pointed }) {
            switch item.state {
            case .here: return String(localized: "En \(FileManager.default.displayName(atPath: item.url.deletingLastPathComponent().path))")
            case .trashed: return String(localized: "Está en la papelera")
            case .missing: return String(localized: "Ya no se encuentra")
            }
        }
        return store.items.isEmpty ? "" : store.items.count == 1 ? String(localized: "1 elemento") : String(localized: "\(store.items.count) elementos")
    }
}

private struct ShelfCell: View {
    @Environment(\.theme) private var theme
    let item: ShelfItem
    let isPointed: Bool, isSelected: Bool
    let drag: () -> DragArea.Actions
    let remove: () -> Void
    @State private var picture: NSImage?

    var body: some View {
        let actions = drag()
        VStack(spacing: 5) {
            Group {
                if let picture { Image(nsImage: picture).resizable().scaledToFit() } else { Color.clear }
            }
            .frame(width: 58, height: 50).opacity(item.state == .here ? 1 : 0.35)
            Text(item.name).lettering(.caption).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(item.state == .here ? Palette.ink : Palette.muted)
        }
        .padding(EdgeInsets(top: 9, leading: 6, bottom: 7, trailing: 6)).frame(maxWidth: .infinity)
        .background(isPointed || isSelected ? theme.glow : theme.chip, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay { if isSelected { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.accent, lineWidth: 2) } }
        .overlay { DragArea(actions: actions, picture: picture) }
        .overlay(alignment: .topLeading) {
            if item.state != .here {
                Image(systemName: item.state == .trashed ? "trash" : "questionmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.cautionIcon).padding(8).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isPointed {
                Button("Quitar del bolsillo", systemImage: "xmark.circle.fill", action: remove)
                    .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 15)).foregroundStyle(Palette.muted).padding(4).help("Quitar del bolsillo")
            }
        }
        .task(id: item.path) { picture = await Self.picture(of: item) }
        .accessibilityElement(children: .ignore).accessibilityLabel(item.name)
        .accessibilityValue(item.state == .here ? "" : item.state == .trashed ? String(localized: "Está en la papelera") : String(localized: "Ya no se encuentra"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton).accessibilityAction { actions.open?() }
        .accessibilityAction(named: "Seleccionar") { actions.press?(true, false) }
        .accessibilityAction(named: "Mostrar en Finder") { actions.show?() }
        .accessibilityAction(named: "Quitar del bolsillo") { remove() }
    }

    /// Del tamaño justo: una foto grande no se carga entera.
    private static func picture(of item: ShelfItem) async -> NSImage? {
        let icon = NSWorkspace.shared.icon(forFile: item.path)
        guard item.state == .here else { return icon }
        let request = QLThumbnailGenerator.Request(fileAt: item.url, size: CGSize(width: 58, height: 50), scale: 2, representationTypes: .thumbnail)
        return (try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request))?.nsImage ?? icon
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
        var remove: (() -> Void)?
        var isHere = true
    }
    let actions: Actions
    var picture: NSImage?

    func makeNSView(context: Context) -> Source { Source() }
    func updateNSView(_ view: Source, context: Context) { (view.actions, view.picture) = (actions, picture) }

    final class Source: NSView, NSDraggingSource {
        var actions: Actions?
        var picture: NSImage?
        private var start: NSPoint?
        private var held: Set<ShelfItem.ID> = []

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func isAccessibilityElement() -> Bool { false }

        override func mouseDown(with event: NSEvent) {
            start = event.locationInWindow
            actions?.press?(event.modifierFlags.contains(.command), event.modifierFlags.contains(.shift))
        }
        override func mouseUp(with event: NSEvent) {
            // Tras arrastrar ya no hay principio.
            guard start != nil else { return }
            start = nil
            guard event.modifierFlags.isDisjoint(with: [.command, .shift]) else { return }
            if event.clickCount == 2 { actions?.open?() } else { actions?.release?() }
        }
        override func mouseDragged(with event: NSEvent) {
            guard let from = start, hypot(event.locationInWindow.x - from.x, event.locationInWindow.y - from.y) > 4, let actions else { return }
            start = nil
            let items = actions.items()
            guard !items.isEmpty else { return NSSound.beep() }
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
            guard let start else { return }
            // En una lista larga, al llegar al borde sigue bajando.
            autoscroll(with: event)
            let now = convert(event.locationInWindow, from: nil)
            guard isSweeping || hypot(now.x - start.x, now.y - start.y) > 3 else { return }
            isSweeping = true
            let rect = CGRect(x: min(start.x, now.x), y: min(start.y, now.y), width: abs(now.x - start.x), height: abs(now.y - start.y))
            actions?.sweep(rect.intersection(bounds), event.modifierFlags.contains(.command))
        }
        override func mouseUp(with event: NSEvent) {
            (start, isSweeping) = (nil, false)
            actions?.end()
        }

        override func keyDown(with event: NSEvent) { interpretKeyEvents([event]) }
        override func selectAll(_ sender: Any?) { actions?.all() }
        /// Solo salen del bolsillo: los archivos no se tocan.
        override func deleteBackward(_ sender: Any?) { actions?.remove() }
        override func deleteForward(_ sender: Any?) { actions?.remove() }
        override func cancelOperation(_ sender: Any?) { if actions?.clear() != true { window?.cancelOperation(sender) } }
    }
}
