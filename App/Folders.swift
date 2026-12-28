import SwiftUI

/// La carpeta de Brisa: la misma forma para elegir qué ordenar, para los grupos de la propuesta y para contar cómo acabó.
/// Colores lisos y sin animación: se dibuja una vez.
private struct FolderBack: Shape {
    var drop: CGFloat = 8
    var radius: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        let tab = rect.minX + rect.width * 0.46, slope = drop * 1.1, shoulder = rect.minY + drop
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
    func body(content: Content) -> some View {
        let front = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background(cover, in: front).contrastBorder(front).padding(.top, lip)
            .background { FolderBack(drop: drop, radius: radius).fill(theme.accent.opacity(0.55)) }
    }
}

/// Carpeta que se pulsa. El contenido es un `Label` con el icono de Brisa.
struct FolderButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.lettering(.strong).lineLimit(1).minimumScaleFactor(0.85)
            .padding(.leading, 11).padding(.trailing, 4).padding(.top, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(FolderSurface(cover: isHovering && isEnabled ? theme.chip : theme.card, lip: 14, radius: 12))
            .frame(height: 82)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
            .contentShape(.rect).contentShape(.focusEffect, .rect(cornerRadius: 12))
            .onHover { isHovering = $0 }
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

extension KnownFolder {
    var icon: BrisaIcon {
        switch kind {
        case .downloads: .downloads
        case .desktop: .desktop
        case .documents: .documents
        case .other: .organize
        }
    }
}
