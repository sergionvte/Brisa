import AppKit
import QuickLookThumbnailing
import SwiftUI

/// La tarjeta del estante: miniaturas que se arrastran a donde hagan falta.
struct ShelfView: View {
    static let size = CGSize(width: 340, height: 350)

    @Environment(\.theme) private var theme
    let store: ShelfStore
    let model: EdgeNotes.Model
    let pin: () -> Void
    let close: () -> Void
    /// Verdadero al empezar a sacar algo y falso al soltarlo.
    let dragging: (Bool) -> Void
    @State private var pointed: ShelfItem.ID?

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
            Text("Estante").lettering(.section).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button(model.isPinned ? "Soltar" : "Dejar a la vista", systemImage: model.isPinned ? "pin.fill" : "pin", action: pin)
                    .contentTransition(.symbolEffect(.replace)).animation(.snappy(duration: 0.25), value: model.isPinned)
                    .help(model.isPinned ? "Soltar" : "Dejar a la vista")
                Menu {
                    let lost = store.items.filter { $0.state != .here }
                    if !lost.isEmpty && lost.count < store.items.count { Button("Quitar los que no están") { store.remove(Set(lost.map(\.id))) } }
                    Button("Vaciar el estante") { store.remove(Set(store.items.map(\.id))) }.disabled(store.items.isEmpty)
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
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(store.items) { item in
                    ShelfCell(item: item, isPointed: pointed == item.id, drag: { source(item) }, remove: { store.remove([item.id]) })
                        .onHover { isIn in if isIn { pointed = item.id } else if pointed == item.id { pointed = nil } }
                }
            }
            .padding(.trailing, 6)
        }
        .scrollIndicators(.automatic).frame(maxHeight: .infinity)
    }

    private func source(_ item: ShelfItem) -> DragArea.Actions {
        .init(items: { store.ready([item.id]) }, dragging: dragged, taken: taken, open: { open(item) }, show: { show(item) }, remove: { store.remove([item.id]) }, isHere: item.state == .here)
    }
    private func dragged(_ isStarting: Bool) {
        dragging(isStarting)
        if !isStarting { store.locateSoon() }
    }
    /// Cancelar el arrastre no quita nada: solo cuenta lo que llegó a otro sitio.
    private func taken(_ ids: Set<ShelfItem.ID>) { if Utilities.shared.shelfForgets { store.remove(ids) } }
    private func open(_ item: ShelfItem) { if let now = store.ready([item.id]).first { NSWorkspace.shared.open(now.url) } else { NSSound.beep() } }
    private func show(_ item: ShelfItem) { if let now = store.ready([item.id]).first { NSWorkspace.shared.activateFileViewerSelecting([now.url]) } else { NSSound.beep() } }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(status).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            if store.items.count(where: { $0.state == .here }) > 1 {
                Label("Sacar todos", systemImage: "square.stack.3d.up").lettering(.strong)
                    .padding(.horizontal, 12).frame(height: 28).background(theme.chip, in: .rect(cornerRadius: 11, style: .continuous))
                    .overlay { DragArea(actions: .init(items: { store.ready(store.items.map(\.id)) }, dragging: dragged, taken: taken)) }
                    .help("Arrástralo para sacarlos todos juntos")
                    .accessibilityElement(children: .combine).accessibilityHint("Arrástralo para sacarlos todos juntos")
            }
        }
        .frame(height: 32)
    }

    /// Con el puntero encima de uno, dónde está ahora.
    private var status: String {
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
    let isPointed: Bool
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
        .background(isPointed ? theme.glow : theme.chip, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay { DragArea(actions: actions, picture: picture) }
        .overlay(alignment: .topLeading) {
            if item.state != .here {
                Image(systemName: item.state == .trashed ? "trash" : "questionmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.cautionIcon).padding(8).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isPointed {
                Button("Quitar del estante", systemImage: "xmark.circle.fill", action: remove)
                    .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 15)).foregroundStyle(Palette.muted).padding(4).help("Quitar del estante")
            }
        }
        .task(id: item.path) { picture = await Self.picture(of: item) }
        .accessibilityElement(children: .ignore).accessibilityLabel(item.name)
        .accessibilityValue(item.state == .here ? "" : item.state == .trashed ? String(localized: "Está en la papelera") : String(localized: "Ya no se encuentra"))
        .accessibilityAddTraits(.isButton).accessibilityAction { actions.open?() }
        .accessibilityAction(named: "Mostrar en Finder") { actions.show?() }
        .accessibilityAction(named: "Quitar del estante") { remove() }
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

        override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
        override func mouseUp(with event: NSEvent) {
            start = nil
            if event.clickCount == 2 { actions?.open?() }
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
            let menu = NSMenu()
            if actions.isHere {
                if let open = actions.open { menu.addItem(Choice(String(localized: "Abrir"), open)) }
                if let show = actions.show { menu.addItem(Choice(String(localized: "Mostrar en Finder"), show)) }
                menu.addItem(.separator())
            }
            menu.addItem(Choice(String(localized: "Quitar del estante"), remove))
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
