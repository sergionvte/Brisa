import SwiftUI

/// La carpeta de Brisa: la misma forma para elegir qué ordenar, para los grupos de la propuesta y para contar cómo acabó.
/// Colores lisos y sin animación: se dibuja una vez.
struct FolderBack: Shape {
    var drop: CGFloat = 8
    var radius: CGFloat = 12
    /// Ancho de la lengüeta, sobre el total.
    var tab: CGFloat = 0.46

    func path(in rect: CGRect) -> Path {
        let tab = rect.minX + rect.width * self.tab, slope = drop * 1.1, shoulder = rect.minY + drop
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY - radius))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + radius, y: rect.minY), radius: radius)
            path.addLine(to: CGPoint(x: tab - slope, y: rect.minY))
            path.addCurve(to: CGPoint(x: tab + slope, y: shoulder), control1: CGPoint(x: tab, y: rect.minY), control2: CGPoint(x: tab, y: shoulder))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: shoulder), tangent2End: CGPoint(x: rect.maxX, y: shoulder + radius), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - radius, y: rect.maxY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - radius), radius: radius)
            path.closeSubpath()
        }
    }
}

/// Lengüeta detrás y tapa delante, con lo que lleve encima.
private struct FolderSurface: ViewModifier {
    @Environment(\.theme) private var theme
    let cover: Color
    let lip: CGFloat
    var drop: CGFloat = 8
    let radius: CGFloat
    var tab: CGFloat = 0.46
    var isChosen = false
    func body(content: Content) -> some View {
        let front = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background(cover, in: front).contrastBorder(front)
            .overlay { if isChosen { front.strokeBorder(theme.accent, lineWidth: 2) } }
            .padding(.top, lip)
            .background { FolderBack(drop: drop, radius: radius, tab: tab).fill(theme.accent.opacity(isChosen ? 1 : 0.55)) }
    }
}

/// Carpeta que se pulsa.
struct FolderButton: View {
    enum Size {
        case menu, home, page
        var height: CGFloat { switch self { case .menu: 82; case .home: 96; case .page: 88 } }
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
                if let note { Text(note).lettering(.caption).foregroundStyle(Palette.muted) }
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
        let isMenu = size == .menu, isActive = isHovering && isEnabled
        let label = configuration.label.lettering(.strong).lineLimit(1).minimumScaleFactor(isMenu ? 0.85 : 1)
            .padding(.leading, isMenu ? 11 : 14).padding(.trailing, isMenu ? 4 : 10).padding(.top, 10).padding(.bottom, isMenu ? 11 : 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        Group {
            if isOutline {
                let shape = FolderBack(tab: 0.4)
                label.padding(.top, 14).background {
                    shape.fill(isActive ? theme.card : .clear).overlay { shape.stroke(Palette.soft.opacity(0.6), style: .init(lineWidth: 1.5, dash: [4, 4])) }.padding(1)
                }
            } else {
                label.modifier(FolderSurface(cover: isActive ? theme.chip : theme.card, lip: 14, radius: 12, tab: isMenu ? 0.46 : 0.4, isChosen: isChosen))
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

/// Carpeta grande de los momentos sin lista, siempre a la misma altura, para que nada salte de un estado a otro.
struct FolderMark<Mark: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    var line: String?
    @ViewBuilder let mark: Mark

    var body: some View {
        VStack(spacing: 14) {
            // La carpeta se dibuja también sin marca.
            Color.clear.overlay { mark }.modifier(FolderSurface(cover: theme.card, lip: 14, radius: 11))
                .frame(width: 92, height: 74).accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(title).headline(.section)
                if let line { Text(line).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true) }
            }
            .multilineTextAlignment(.center).padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity).padding(.top, 8)
    }
}

/// Carpetita de una fila.
struct FolderGlyph: View {
    @Environment(\.theme) private var theme
    var body: some View {
        Color.clear.modifier(FolderSurface(cover: theme.chip, lip: 6, drop: 3, radius: 4)).frame(width: 26, height: 21).accessibilityHidden(true)
    }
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
