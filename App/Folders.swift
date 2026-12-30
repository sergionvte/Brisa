import SwiftUI

/// Carpeta que se pulsa.
struct FolderButton: View {
    enum Size {
        case menu, home, page
        var height: CGFloat { switch self { case .menu: 72; case .home: 104; case .page: 72 } }
    }
    let folder: KnownFolder
    let size: Size
    var isChosen = false
    /// Qué hace pulsarla, si no es ordenar esa carpeta.
    var note: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                IconView(icon: folder.icon, size: size == .menu ? 22 : note == nil ? 24 : 20)
                Spacer(minLength: 0)
                Text(folder.name).truncationMode(.middle)
                if let note { Text(note).lettering(.caption).opacity(0.9) }
            }
        }
        .buttonStyle(FolderButtonStyle(size: size, isChosen: isChosen))
        .help(note == nil ? String(localized: "Ordenar \(folder.name)") : folder.url.path)
        .accessibilityLabel(note.map { "\(folder.name). \($0)" } ?? String(localized: "Ordenar \(folder.name)"))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// `isOutline`: todavía no es una carpeta, solo su contorno.
struct FolderButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    var size: FolderButton.Size
    var isChosen = false
    var isOutline = false
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        let isMenu = size == .menu, tile = RoundedRectangle(cornerRadius: 14, style: .continuous), isActive = isHovering && isEnabled
        let label = configuration.label.lettering(.strong).lineLimit(1).minimumScaleFactor(size == .home ? 1 : 0.85)
            .padding(.leading, size == .home ? 14 : 11).padding(.trailing, size == .home ? 10 : 7).padding(.top, 10).padding(.bottom, isMenu ? 11 : 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        Group {
            if isOutline {
                label.background { tile.fill(isActive ? theme.chip : .clear).strokeBorder(Palette.muted, lineWidth: 1.5) }
            } else {
                label.foregroundStyle(isChosen ? theme.onAccent : Palette.ink)
                    // El panel no tiene tarjeta debajo: sus piezas son un tono más oscuras.
                    .background {
                        tile.fill(isChosen ? theme.accent : isMenu ? isActive ? theme.chip : theme.card : isActive ? theme.glow : theme.chip)
                        HoverGust(isHovering: isActive, color: isChosen ? theme.onAccent.opacity(0.6) : theme.accent, radius: 14, isInset: isChosen)
                    }
                    .contrastBorder(tile)
            }
        }
        .frame(height: size.height)
        .opacity(!isEnabled ? 0.4 : 1).pressable(configuration.isPressed, isHovering: isHovering)
        .contentShape(.rect).contentShape(.focusEffect, .rect(cornerRadius: 12))
        .onHover { isHovering = $0 }
    }
}

/// «Ordenar una carpeta», en Inicio y en el panel.
struct FoldersTitle: View {
    var isSmall = false
    var body: some View {
        BlockTitle(title: String(localized: "Ordenar una carpeta"),
                   value: OrganizerStore.shared.isWorking ? String(localized: "Brisa ya está ordenando.") : String(localized: "Verás los cambios antes"), isSmall: isSmall)
    }
}

/// Carpeta de una fila.
struct FolderGlyph: View {
    var body: some View { IconView(icon: .organize, size: 18).frame(width: 24) }
}

extension OrganizerMove {
    /// Aviso de que ya hay otro archivo con su nombre.
    var newName: String? { isRenamed ? String(localized: "Se llamará \(to.lastPathComponent)") : nil }
}

extension KnownFolder {
    /// Deja Organizar en esta carpeta. También cambia el modo: si se quedó en Proyectos, propondría mover proyectos.
    func chooseInWindow() {
        UserDefaults.standard.set(Organizer.Mode.files.rawValue, forKey: "organizeMode")
        UserDefaults.standard.set(url.path, forKey: "organizeFolder")
    }
    var icon: BrisaIcon {
        switch kind {
        case .downloads: .downloads
        case .desktop: .desktop
        case .documents: .documents
        case .developer: .hammer
        case .other: .organize
        }
    }
}
