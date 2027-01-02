import SwiftUI

/// Un gesto que se enseña con un dibujo: con qué se hace y lo que pasa en la pantalla.
enum GestureScene: Hashable, Sendable {
    enum Effect: Hashable, Sendable {
        case slide(EdgeActions.Slide), tap(EdgeActions.Tap)
        /// Un sitio sin nada elegido: se ve el gesto y la pantalla no cambia.
        case off
        var name: String { switch self { case .slide(let action): action.name; case .tap(let action): action.name; case .off: String(localized: "Apagado") } }
    }
    case notes(onLeft: Bool), pocket(onLeft: Bool), clipboard(onLeft: Bool)
    case trackpad(TrackpadZone, Effect)
    case windows(held: String, key: String)
    case mouse
    case middleClick(withFingers: Bool)
    /// `follows`: la página va hacia donde va el dedo.
    case scroll(onTrackpad: Bool, follows: Bool)
    case menuBar

    var seconds: Double { switch self { case .mouse: 5; case .windows: 4.4; default: 3.6 } }
    /// Por dónde empieza la primera vuelta. En el trackpad, con el dedo ya apoyado: se acaba de señalar ese borde y esperar a que llegue se hacía largo.
    var lead: Double { switch self { case .trackpad(.corner, _): 0.14; case .trackpad: 0.17; default: 0 } }
    /// Si además de la pantalla se dibuja lo que se toca.
    var hasDevice: Bool { switch self { case .notes, .pocket, .clipboard, .menuBar: false; default: true } }
    /// El instante que mejor lo cuenta sin moverse: a mitad de camino si hay recorrido; si no, el final.
    var still: Double { switch self { case .trackpad(_, .slide), .scroll: 0.55; case .trackpad, .middleClick: 0.8; default: 1 } }
    /// Las teclas solo cambian al pulsarlas: con 50 instantes sobra, y entre uno y otro no se pinta nada.
    func shown(_ part: ScenePicture.Part, at progress: Double) -> Double {
        if case .windows = self, part == .device { (progress * 50).rounded(.down) / 50 } else { progress }
    }
    /// Lo que lee VoiceOver, si no lo cuenta ya el texto de al lado.
    var text: String? {
        switch self {
        case .notes(true): String(localized: "Lleva el puntero al borde izquierdo: sale una barra con un punto por nota. Con un clic se abre.")
        case .notes(false): String(localized: "Lleva el puntero al borde derecho: sale una barra con un punto por nota. Con un clic se abre.")
        case .clipboard: String(localized: "Lleva el puntero al borde y abre «Portapapeles». Lo que elijas se pega donde estés escribiendo.")
        case .pocket: String(localized: "Arrastra archivos hacia el borde: el bolsillo se abre solo. Suéltalos dentro.")
        default: nil
        }
    }
}

/// El reloj de una escena, para que sus dos mitades vayan a la vez.
@MainActor @Observable final class SceneClock {
    private(set) var isPlaying = false
    /// Quieta: sin haberse visto aún, el instante que mejor la cuenta; después, el final.
    @ObservationIgnored private(set) var hasPlayed = false
    /// Desde la segunda vuelta, el final de la anterior se funde con el principio.
    @ObservationIgnored private(set) var isRepeat = false
    @ObservationIgnored private(set) var start = Date.now
    @ObservationIgnored private var scene: GestureScene?

    /// Sin `loops`, acaba la vuelta que esté a medias y se para.
    func play(_ scene: GestureScene, loops: Bool) async {
        if loops || self.scene != scene { (isRepeat, hasPlayed, isPlaying) = (false, false, false) }
        self.scene = scene
        guard loops else {
            if isPlaying, (try? await Task.sleep(for: .seconds(max(0, scene.seconds - Date.now.timeIntervalSince(start))))) != nil { isPlaying = false }
            return
        }
        while true {
            let lead = isRepeat ? 0 : scene.lead * scene.seconds
            (start, hasPlayed, isPlaying) = (.now - lead, true, true)
            guard (try? await Task.sleep(for: .seconds(scene.seconds - lead))) != nil else { return }
            isPlaying = false
            // Un respiro para ver cómo queda.
            guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            isRepeat = true
        }
    }

    /// Por dónde va; al cambiar de escena, la nueva empieza desde el principio.
    func progress(of scene: GestureScene, at date: Date) -> Double {
        if self.scene != nil, self.scene != scene { return scene.lead }
        return isPlaying ? min(max(date.timeIntervalSince(start) / scene.seconds, 0), 1) : hasPlayed ? 1 : scene.still
    }
    /// Lo que aún se ve del final de la vuelta anterior.
    func echo(at date: Date) -> Double { isPlaying && isRepeat ? max(0, 1 - date.timeIntervalSince(start) / 0.35) : 0 }
}

/// Repite la escena mientras se ve y Brisa está delante. Fuera de eso no se mueve ni gasta.
private struct ScenePlayer: ViewModifier {
    private struct Turn: Hashable { let scene: GestureScene, loops: Bool }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive
    @State private var isVisible = false
    let scene: GestureScene, clock: SceneClock

    func body(content: Content) -> some View {
        content.onScrollVisibilityChange(threshold: 0.3) { isVisible = $0 }
            .onAppear { ScenePictures.shared.enter() }.onDisappear { ScenePictures.shared.leave() }
            .task(id: Turn(scene: scene, loops: isVisible && appearsActive && !reduceMotion)) { await clock.play(scene, loops: isVisible && appearsActive && !reduceMotion) }
    }
}
extension View { func plays(_ scene: GestureScene, on clock: SceneClock) -> some View { modifier(ScenePlayer(scene: scene, clock: clock)) } }

/// El dibujo encima de las opciones.
struct HowTo: View {
    let scene: GestureScene
    @State private var clock = SceneClock()

    var body: some View {
        VStack(spacing: 8) {
            if scene.hasDevice { ScenePicture(scene: scene, part: .device, clock: clock) }
            ScenePicture(scene: scene, part: .screen, clock: clock)
        }
        .accessibilityElement().accessibilityLabel(scene.text ?? "").accessibilityAddTraits(.isImage).accessibilityHidden(scene.text == nil)
        .plays(scene, on: clock)
    }
}

/// Una de las dos mitades del dibujo.
struct ScenePicture: View {
    enum Part { case device, screen }
    @Environment(\.theme) private var theme
    let scene: GestureScene, part: Part, clock: SceneClock

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        // A 30 imágenes por segundo: con cada una macOS repasa la ventana entera, y a 60 gasta el doble.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !clock.isPlaying)) { timeline in
            let echo = part == .screen ? clock.echo(at: timeline.date) : 0
            SceneCanvas(scene: scene, part: part, progress: scene.shown(part, at: clock.progress(of: scene, at: timeline.date)))
                .overlay { if echo > 0 { SceneCanvas(scene: scene, part: part, progress: 1).opacity(echo) } }
        }
        .background { if part == .screen { SceneCanvas() } }
        .aspectRatio(240 / 150, contentMode: .fit).background(theme.track).clipShape(shape).contrastBorder(shape)
    }
}

/// Un instante de la escena o, sin ella, el fondo del Mac en pequeño.
struct SceneCanvas: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale
    var scene: GestureScene?, part = ScenePicture.Part.screen, progress = 1.0
    var body: some View {
        let colors = SceneColors.of(theme, isDark: scheme == .dark, isContrasted: contrast == .increased)
        Canvas { context, size in
            context.scaleBy(x: size.width / 240, y: size.width / 240)
            let stage = Stage(context: context, theme: colors, time: progress, scale: size.width / 240 * displayScale)
            if let scene { if part == .screen { stage.screen(scene) } else { stage.device(scene) } } else { stage.desk() }
        }
    }
}

/// Lo ya pintado de las escenas que se están viendo. Se suelta al dejar de verlas.
@MainActor final class ScenePictures {
    static let shared = ScenePictures()
    private struct Key: Hashable { let name: String, scale: Double }
    private var pictures: [Key: Image] = [:]
    private var viewers = 0

    func picture(_ name: String, size: CGSize, scale: Double, _ draw: @escaping (inout GraphicsContext) -> Void) -> Image? {
        // Sin nadie mirando, como al hacer una captura, no se guarda nada.
        guard viewers > 0 else { return nil }
        let key = Key(name: name, scale: scale)
        if let picture = pictures[key] { return picture }
        let renderer = ImageRenderer(content: Canvas { context, _ in draw(&context) }.frame(width: size.width, height: size.height))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        let picture = Image(decorative: image, scale: scale)
        pictures[key] = picture
        return picture
    }
    func clear() { pictures = [:] }
    func enter() { viewers += 1 }
    func leave() {
        viewers -= 1
        if viewers == 0 { clear() }
    }
}

/// Los colores de las escenas ya calculados. Los del tema se calculan cada vez que se usan, y aquí son cientos por imagen.
@MainActor struct SceneColors {
    let accent: Color, onAccent: Color, ink: Color, wallTop: Color, wallBottom: Color, pane: Color, bar: Color, well: Color, line: Color
    private let tints: [Note.Tint: Color]
    func color(_ tint: Note.Tint) -> Color { tints[tint]! }

    nonisolated static func plain(_ hex: UInt32) -> Color { Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }

    private struct Key: Hashable { let theme: Theme, isDark: Bool, isContrasted: Bool }
    private static var last: (key: Key, colors: SceneColors)?

    static func of(_ theme: Theme, isDark: Bool, isContrasted: Bool) -> SceneColors {
        let key = Key(theme: theme, isDark: isDark, isContrasted: isContrasted)
        if let last, last.key == key { return last.colors }
        let appearance = NSAppearance(named: isDark ? isContrasted ? .accessibilityHighContrastDarkAqua : .darkAqua : isContrasted ? .accessibilityHighContrastAqua : .aqua)
        func fixed(_ color: Color) -> Color {
            var result = color
            appearance?.performAsCurrentDrawingAppearance { if let fixed = NSColor(color).usingColorSpace(.displayP3) { result = Color(fixed) } }
            return result
        }
        let colors = SceneColors(accent: fixed(theme.accent), onAccent: fixed(theme.onAccent), ink: fixed(Palette.ink), wallTop: fixed(theme.wallTop), wallBottom: fixed(theme.wallBottom),
                                 pane: fixed(theme.pane), bar: fixed(theme.bar), well: fixed(theme.well), line: fixed(theme.line),
                                 tints: Dictionary(uniqueKeysWithValues: [Note.Tint.amber, .blue, .green].map { ($0, fixed($0.color)) }))
        last = (key, colors)
        ScenePictures.shared.clear()
        return colors
    }
}
