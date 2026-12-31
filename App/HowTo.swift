import SwiftUI

/// Un gesto que se enseña con un dibujo: con qué se hace y lo que pasa en la pantalla.
enum GestureScene: Hashable, Sendable {
    enum Effect: Hashable, Sendable {
        case slide(EdgeActions.Slide), tap(EdgeActions.Tap)
        /// Un sitio sin nada elegido: se ve el gesto y la pantalla no cambia.
        case off
        var name: String { switch self { case .slide(let action): action.name; case .tap(let action): action.name; case .off: String(localized: "Apagado") } }
    }
    case notes(onLeft: Bool), pocket(onLeft: Bool)
    case trackpad(TrackpadZone, Effect)
    case windows(held: String, key: String)
    case mouse
    case middleClick(withFingers: Bool)
    /// `follows`: la página va hacia donde va el dedo.
    case scroll(onTrackpad: Bool, follows: Bool)
    case menuBar

    var seconds: Double { switch self { case .mouse: 5; case .windows: 4.4; default: 3.6 } }
    /// Si además de la pantalla se dibuja lo que se toca.
    var hasDevice: Bool { switch self { case .notes, .pocket, .menuBar: false; default: true } }
    /// El instante que mejor lo cuenta sin moverse: a mitad de camino si hay recorrido; si no, el final.
    var still: Double { switch self { case .trackpad(_, .slide), .scroll: 0.55; default: 1 } }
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
                if scene.hasDevice { ScenePicture(scene: scene, part: .device, run: run) }
                ScenePicture(scene: scene, part: .screen, run: run)
            }
            .accessibilityElement().accessibilityLabel(scene.text ?? "").accessibilityAddTraits(.isImage).accessibilityHidden(scene.text == nil)
            // Con «Reducir movimiento» el dibujo no se mueve.
            if !reduceMotion { Button("Ver otra vez") { run += 1 }.buttonStyle(.pill).accessibilityHidden(true) }
        }
        // Al verse entero, no al crearse: el del bolsillo puede quedar más abajo.
        .onScrollVisibilityChange(threshold: 0.9) { if $0, run == 0, !reduceMotion { run = 1 } }
        .onChange(of: scene) { if !reduceMotion { run += 1 } }
    }
}

/// Una de las dos mitades del dibujo. Con `run` a 0 está quieta.
struct ScenePicture: View {
    enum Part { case device, screen }
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: GestureScene, part: Part, run: Int

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Group {
            if run == 0 || reduceMotion { SceneCanvas(progress: scene.still, scene: scene, part: part) } else {
                Played(seconds: scene.seconds) { SceneCanvas(progress: $0, scene: scene, part: part) }.id(run)
            }
        }
        .aspectRatio(240 / 150, contentMode: .fit).background(theme.track).clipShape(shape)
        .contrastBorder(shape)
    }
}

/// Va de 0 a 1 una sola vez, al aparecer, y se para. Para repetirlo se cambia su `id`.
/// A 60 imágenes por segundo: a 120, que es lo que harían las animaciones de SwiftUI, gasta el doble y se ve igual.
private struct Played<Content: View>: View {
    let seconds: Double
    @ViewBuilder let content: (Double) -> Content
    @State private var start = Date.now
    @State private var isDone = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: isDone)) { content(isDone ? 1 : min(max($0.date.timeIntervalSince(start) / seconds, 0), 1)) }
            .task {
                try? await Task.sleep(for: .seconds(seconds))
                isDone = true
            }
    }
}

struct SceneCanvas: View {
    @Environment(\.theme) private var theme
    let progress: Double, scene: GestureScene, part: ScenePicture.Part
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 240, y: size.width / 240)
            let stage = Stage(context: context, theme: theme, time: progress)
            if part == .screen { stage.screen(scene) } else { stage.device(scene) }
        }
    }
}
