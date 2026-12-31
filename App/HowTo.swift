import SwiftUI

/// Enseña un gesto y lo que consigue. Se mueve al aparecer y cuando se pide; nunca en bucle.
struct HowTo: View {
    enum Scene: Sendable {
        case notes, pocket
        /// Lo que lee VoiceOver.
        func text(onLeft: Bool) -> String {
            switch self {
            case .notes: onLeft ? String(localized: "Lleva el puntero al borde izquierdo: salen las pestañas. Con un clic se abre la nota.")
                : String(localized: "Lleva el puntero al borde derecho: salen las pestañas. Con un clic se abre la nota.")
            case .pocket: String(localized: "Arrastra archivos hacia el borde: el bolsillo se abre solo. Suéltalos dentro.")
            }
        }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme
    let scene: Scene, onLeft: Bool
    @State private var run = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if run == 0 { EdgeScene(progress: 1, scene: scene, onLeft: onLeft) } else {
                    Played(seconds: 3.4) { EdgeScene(progress: $0, scene: scene, onLeft: onLeft) }.id(run)
                }
            }
            .aspectRatio(240 / 140, contentMode: .fit).background(theme.ground, in: shape).clipShape(shape).contrastBorder(shape)
            .accessibilityElement().accessibilityLabel(scene.text(onLeft: onLeft)).accessibilityAddTraits(.isImage)
            // Con «Reducir movimiento» el dibujo ya enseña el final.
            if !reduceMotion { Button("Ver otra vez") { run += 1 }.buttonStyle(.pill).accessibilityHidden(true) }
        }
        // Al verse entero, no al crearse: el del bolsillo puede quedar más abajo.
        .onScrollVisibilityChange(threshold: 0.9) { if $0, run == 0, !reduceMotion { run = 1 } }
        .onChange(of: onLeft) { if !reduceMotion { run += 1 } }
    }
}

/// Va de 0 a 1 una sola vez, al aparecer. Para repetirlo se cambia su `id`.
struct Played<Content: View>: View {
    let seconds: Double
    var ended: @MainActor () -> Void = {}
    @ViewBuilder let content: (Double) -> Content
    @State private var progress = 0.0
    var body: some View {
        content(progress).onAppear { withAnimation(.linear(duration: seconds)) { progress = 1 } completion: { ended() } }
    }
}

/// Qué parte de `from`…`to` ha pasado, con salida y llegada suaves.
func eased(_ time: Double, _ from: Double, _ to: Double) -> Double {
    let part = min(max((time - from) / (to - from), 0), 1)
    return part * part * (3 - 2 * part)
}
func mix(_ from: Double, _ to: Double, _ amount: Double) -> Double { from + (to - from) * amount }

extension GraphicsContext {
    func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double, _ color: Color, opacity: Double = 1) {
        fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .continuous), with: .color(color.opacity(opacity)))
    }
}

/// La pantalla con las notas o el bolsillo a un lado. Las medidas son para el derecho; `side` las pasa al izquierdo.
private struct EdgeScene: View, Animatable {
    @Environment(\.theme) private var theme
    var progress: Double
    let scene: HowTo.Scene, onLeft: Bool
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 240, y: size.height / 140)
            window(context)
            let pointer = scene == .notes ? notes(context) : pocket(context)
            context.translateBy(x: side(pointer.x), y: pointer.y)
            context.fill(Self.arrow, with: .color(.black))
            context.stroke(Self.arrow, with: .color(.white), lineWidth: 1.4)
        }
    }

    private static let arrow = Path { path in
        path.addLines([.zero, CGPoint(x: 0, y: 16.5), CGPoint(x: 4, y: 12.8), CGPoint(x: 6.8, y: 19), CGPoint(x: 9.8, y: 17.6), CGPoint(x: 7, y: 11.6), CGPoint(x: 12.2, y: 11.6)])
        path.closeSubpath()
    }

    private func side(_ x: Double, _ width: Double = 0) -> Double { onLeft ? 240 - x - width : x }

    private func window(_ screen: GraphicsContext) {
        let x = side(20, 104)
        screen.box(x, 24, 104, 92, 9, theme.card)
        for (index, width) in [52.0, 78, 66].enumerated() { screen.box(x + 12, 40 + Double(index) * 16, width, 6, 3, Palette.muted, opacity: 0.35) }
    }

    /// Devuelve dónde está el puntero.
    private func notes(_ screen: GraphicsContext) -> CGPoint {
        let near = eased(progress, 0.06, 0.32), open = eased(progress, 0.58, 0.8), press = progress > 0.52 && progress < 0.6 ? 2.0 : 0
        for (index, tint) in [Note.Tint.amber, .blue, .green].enumerated() {
            let out = eased(progress, 0.26 + Double(index) * 0.03, 0.44 + Double(index) * 0.03) * (1 - open), isPointed = index == 1 && progress > 0.3
            screen.box(side(mix(242, isPointed ? 206 : 214, out), 60), 38 + Double(index) * 23, 60, 18, 5, tint.color)
        }
        let x = side(mix(242, 132, open), 98)
        screen.box(x, 24, 98, 92, 11, Note.Tint.blue.color)
        for (index, width) in [56.0, 40, 50].enumerated() {
            screen.box(x + 11, 40 + Double(index) * 20, 11, 11, 3, .white, opacity: 0.9)
            screen.box(x + 28, 42.5 + Double(index) * 20, width, 6, 3, .white, opacity: 0.75)
        }
        return CGPoint(x: mix(96, 222, near), y: mix(122, 69, near) + press)
    }

    private func pocket(_ screen: GraphicsContext) -> CGPoint {
        let carry = eased(progress, 0.08, 0.56), out = eased(progress, 0.34, 0.52), drop = eased(progress, 0.62, 0.7), leave = eased(progress, 0.74, 0.92)
        let x = side(mix(242, 146, out), 84)
        screen.box(x, 20, 84, 100, 12, theme.card)
        screen.box(x + 11, 31, 30, 5, 2.5, Palette.muted, opacity: 0.5)
        // Mientras lleva algo encima, el bolsillo se marca.
        if drop < 1 { screen.stroke(Path(roundedRect: CGRect(x: x + 1, y: 21, width: 82, height: 98), cornerRadius: 11, style: .continuous), with: .color(theme.accent), lineWidth: 2) }
        let hand = CGPoint(x: mix(62, 196, carry), y: mix(92, 74, carry))
        for index in [1, 0] {
            // Van juntos y, al soltarlos, cada uno a su sitio.
            let stacked = CGPoint(x: side(hand.x) - 14 + Double(index) * 5, y: hand.y - 18 - Double(index) * 5), placed = CGPoint(x: x + 12 + Double(index) * 32, y: 52)
            screen.box(mix(stacked.x, placed.x, drop), mix(stacked.y, placed.y, drop), 26, 33, 5, index == 0 ? theme.accent : theme.review)
        }
        return CGPoint(x: mix(hand.x, 134, leave), y: mix(hand.y, 112, leave))
    }
}
