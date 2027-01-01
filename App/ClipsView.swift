import SwiftUI

/// Lo último que se ha copiado. Un clic lo vuelve a copiar.
struct ClipsView: View {
    static let size = CGSize(width: 340, height: 400)

    @Environment(\.theme) private var theme
    let store: ClipStore
    let model: EdgeNotes.Model
    let pin: () -> Void
    let close: () -> Void
    /// La elegida, con el puntero o con las flechas.
    @State private var chosen: Clip.ID?
    /// La que se acaba de copiar.
    @State private var used: Clip.ID?
    @FocusState private var isFocused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            header
            if store.isDenied { denied } else if store.items.isEmpty { empty } else { list }
        }
        .padding(EdgeInsets(top: 14, leading: 20, bottom: 10, trailing: 14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.isOnCard, true)
        .background(theme.card, in: shape).contrastBorder(shape)
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(systemName: "clipboard").foregroundStyle(theme.accent).accessibilityHidden(true)
            Text("Portapapeles").lettering(.section).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button(model.isPinned ? "Soltar" : "Dejar a la vista", systemImage: model.isPinned ? "pin.fill" : "pin", action: pin)
                    .contentTransition(.symbolEffect(.replace)).animation(.snappy(duration: 0.25), value: model.isPinned)
                    .help(model.isPinned ? "Soltar" : "Dejar a la vista")
                Menu {
                    Button("Borrar el historial", action: store.clear).disabled(store.items.isEmpty)
                    Text("Se borra solo al salir de Brisa.")
                } label: { Label("Más opciones", systemImage: "ellipsis") }
                    .menuStyle(.button).menuIndicator(.hidden)
                Button("Cerrar tarjeta", systemImage: "xmark", action: close).help("Cerrar tarjeta")
            }
            .modifier(ButtonGroup())
        }
        .buttonStyle(IconStyle())
    }

    private var empty: some View {
        message("clipboard", String(localized: "Nada copiado todavía"), String(localized: "Lo que copies en cualquier app aparecerá aquí. Las contraseñas que tu gestor marca como secretas no se guardan."))
    }
    private var denied: some View {
        VStack(spacing: 14) {
            message("hand.raised", String(localized: "Falta un permiso de macOS"), String(localized: "Da permiso a Brisa en Ajustes del Sistema, en Pegar desde otras apps."))
            Button("Abrir Ajustes") { openPrivacySettings("Privacy_Pasteboard") }.buttonStyle(.pill).padding(.bottom, 24)
        }
    }
    private func message(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 30)).foregroundStyle(theme.accent).accessibilityHidden(true)
            Text(title).lettering(.strong)
            Text(text).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.trailing, 6)
    }

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(store.items) { clip in
                        ClipRow(clip: clip, isChosen: chosen == clip.id, isUsed: used == clip.id, use: { use(clip.id) }, remove: { store.remove(clip.id) })
                            .onHover { isIn in if isIn { chosen = clip.id } else if chosen == clip.id { chosen = nil } }
                    }
                }
                .padding(.trailing, 6)
            }
            .padding(.leading, -8)
            .focusable().focusEffectDisabled().focused($isFocused)
            .onAppear { isFocused = true }
            .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                let ids = store.items.map(\.id), now = chosen.flatMap(ids.firstIndex), last = ids.count - 1
                let next = press.key == .downArrow ? min((now ?? -1) + 1, last) : max((now ?? 1) - 1, 0)
                guard ids.indices.contains(next) else { return .ignored }
                chosen = ids[next]
                reader.scrollTo(ids[next])
                return .handled
            }
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                guard let id = chosen ?? store.items.first?.id else { return .ignored }
                use(id)
                return .handled
            }
            .onKeyPress(keys: [.delete, .deleteForward], phases: .down) { _ in
                guard let chosen else { return .ignored }
                store.remove(chosen)
                self.chosen = nil
                return .handled
            }
        }
    }

    private func use(_ id: Clip.ID) {
        guard used == nil, store.use(id) else { return NSSound.beep() }
        used = id
        AccessibilityNotification.Announcement(String(localized: "Copiado")).post()
        // El tiempo justo de ver cuál ha sido.
        Task {
            try? await Task.sleep(for: .milliseconds(model.isPinned ? 900 : 260))
            if !model.isPinned { close() }
            used = nil
            store.raise(id)
        }
    }
}

private struct ClipRow: View {
    @Environment(\.theme) private var theme
    let clip: Clip
    let isChosen: Bool
    let isUsed: Bool
    let use: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: use) {
                HStack(spacing: 10) {
                    ClipPicture(clip: clip).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: title).lineLimit(clip.detail == nil ? 2 : 1).truncationMode(clip.isLink ? .middle : .tail)
                        if let detail = clip.detail { Text(detail).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(1) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 8).frame(minHeight: 48)
            }
            .buttonStyle(BareStyle()).accessibilityHint("Volver a copiar").accessibilityAction(named: "Quitar", remove)
            // El hueco es siempre el mismo: el texto no se mueve al pasar por encima.
            ZStack {
                if isUsed { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(theme.accent).accessibilityHidden(true) } else if isChosen {
                    Button("Quitar", systemImage: "xmark", action: remove).buttonStyle(IconStyle()).help("Quitar").accessibilityHidden(true)
                }
            }
            .frame(width: 30)
        }
        .background(isChosen || isUsed ? theme.chip : .clear, in: .rect(cornerRadius: 10, style: .continuous))
    }

    private var title: String { if case .image = clip.content { String(localized: "Imagen") } else { clip.preview } }
}
extension Clip {
    var isLink: Bool { if case .link = content { true } else { false } }
    /// Qué es; nulo si es texto, que ya se ve.
    var detail: String? {
        switch content {
        case .text: nil
        case .link: String(localized: "Enlace")
        case .files(let paths): paths.count == 1 ? String(localized: "Archivo") : String(localized: "\(paths.count) archivos")
        case .image(_, let width, let height): "\(width) × \(height)"
        }
    }
}

struct ClipPicture: View {
    let clip: Clip
    /// En puntos.
    var side = 34
    @State private var picture: NSImage?

    var body: some View {
        Group {
            if let picture { Image(nsImage: picture).resizable().scaledToFit().clipShape(.rect(cornerRadius: 4, style: .continuous)) } else {
                Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Palette.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityHidden(true)
        .task {
            switch clip.content {
            case .files(let paths): picture = paths.first.map { NSWorkspace.shared.icon(forFile: $0) }
            case .image(let file, _, _): picture = await inBackground(.userInitiated) { ClipBoard.thumbnail(file, side: side * 2) }.map { NSImage(cgImage: $0, size: .init(width: $0.width / 2, height: $0.height / 2)) }
            default: break
            }
        }
    }
    private var symbol: String {
        switch clip.content {
        case .text: "text.alignleft"
        case .link: "link"
        case .files: "doc"
        case .image: "photo"
        }
    }
}
