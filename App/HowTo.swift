import SwiftUI

/// Un gesto que se enseña con un dibujo: con qué se hace y lo que pasa en la pantalla.
enum GestureScene: Hashable, Sendable {
    enum Effect: Hashable, Sendable {
        case slide(EdgeActions.Slide), tap(EdgeActions.Tap)
        var name: String { switch self { case .slide(let action): action.name; case .tap(let action): action.name } }
    }
    case notes(onLeft: Bool), pocket(onLeft: Bool)
    case trackpad(TrackpadZone, Effect)
    case windows(held: String, key: String)
    case mouse
    case middleClick(withFingers: Bool)
    /// `follows`: la página va hacia donde va el dedo.
    case scroll(onTrackpad: Bool, follows: Bool)
    case menuBar

    var seconds: Double { switch self { case .trackpad: 2.8; case .mouse: 5; case .windows: 4; default: 3.4 } }
    /// Si debajo de la pantalla va lo que se toca.
    var hasDevice: Bool { switch self { case .notes, .pocket, .menuBar, .trackpad: false; default: true } }
    /// Lo que lee VoiceOver, si no lo cuenta ya el texto de al lado.
    var text: String? {
        switch self {
        case .notes(true): String(localized: "Lleva el puntero al borde izquierdo: salen las pestañas. Con un clic se abre la nota.")
        case .notes(false): String(localized: "Lleva el puntero al borde derecho: salen las pestañas. Con un clic se abre la nota.")
        case .pocket: String(localized: "Arrastra archivos hacia el borde: el bolsillo se abre solo. Suéltalos dentro.")
        default: nil
        }
    }
}

/// El dibujo encima de las opciones. Se mueve al verse, al cambiar algo y cuando se pide; nunca en bucle.
struct HowTo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: GestureScene
    @State private var run = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 8) {
                ScenePicture(scene: scene, part: .screen, run: run)
                if scene.hasDevice { ScenePicture(scene: scene, part: .device, run: run) }
            }
            .accessibilityElement().accessibilityLabel(scene.text ?? "").accessibilityAddTraits(.isImage).accessibilityHidden(scene.text == nil)
            // Con «Reducir movimiento» el dibujo ya enseña el final.
            if !reduceMotion { Button("Ver otra vez") { run += 1 }.buttonStyle(.pill).accessibilityHidden(true) }
        }
        // Al verse entero, no al crearse: el del bolsillo puede quedar más abajo.
        .onScrollVisibilityChange(threshold: 0.9) { if $0, run == 0, !reduceMotion { run = 1 } }
        .onChange(of: scene) { if !reduceMotion { run += 1 } }
    }
}

/// Una de las dos mitades del dibujo. Con `run` a 0 está quieta, en el final.
struct ScenePicture: View {
    enum Part { case device, screen }
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: GestureScene, part: Part, run: Int

    private var isTrackpad: Bool { if case .trackpad = scene { true } else { false } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Group {
            if run == 0 || reduceMotion { SceneCanvas(progress: 1, scene: scene, part: part) } else {
                Played(seconds: scene.seconds) { SceneCanvas(progress: $0, scene: scene, part: part) }.id(run)
            }
        }
        .aspectRatio(part == .screen || isTrackpad ? 240 / 140 : 240 / 84, contentMode: .fit)
        .background { if part == .screen { theme.ground } else if isTrackpad { theme.track } }
        .clipShape(shape)
        .overlay { if isTrackpad, part == .device { shape.strokeBorder(Palette.muted.opacity(0.35)) } }
        .contrastBorder(shape)
    }
}

/// Va de 0 a 1 una sola vez, al aparecer. Para repetirlo se cambia su `id`.
private struct Played<Content: View>: View {
    let seconds: Double
    @ViewBuilder let content: (Double) -> Content
    @State private var progress = 0.0
    var body: some View { content(progress).onAppear { withAnimation(.linear(duration: seconds)) { progress = 1 } } }
}

struct SceneCanvas: View, Animatable {
    @Environment(\.theme) private var theme
    var progress: Double
    let scene: GestureScene, part: ScenePicture.Part
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 240, y: size.width / 240)
            let stage = Stage(context: context, theme: theme, time: progress)
            if part == .screen { stage.screen(scene) } else { stage.device(scene) }
        }
    }
}
