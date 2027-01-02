import SwiftUI

/// Dibuja las escenas de «cómo se usa» en un instante, de 0 a 1. Lo que se toca acaba como empieza, para repetirse sin saltos. Como las de Ajustes del Sistema → Trackpad:
/// a un lado lo que se toca, con trazo grueso; al otro, un Mac en pequeño donde pasa. Cada mitad mide 240 × 150.
@MainActor struct Stage {
    let context: GraphicsContext, theme: SceneColors, time: Double
    /// Píxeles por punto del dibujo.
    var scale = 2.0

    // MARK: Piezas

    /// Lo que se repite igual en cada imagen se pinta una vez y luego solo se coloca: gasta mucho menos que volver a pintarlo.
    private func still(_ name: String, _ frame: CGRect, _ draw: @escaping (Stage) -> Void) {
        let picture = ScenePictures.shared.picture(name, size: frame.size, scale: scale) { context in
            context.translateBy(x: -frame.minX, y: -frame.minY)
            draw(Stage(context: context, theme: theme, time: 0, scale: scale))
        }
        guard let picture else { return draw(self) }
        context.draw(picture, in: frame)
    }


    /// Qué parte de `from`…`to` ha pasado, con salida y llegada suaves.
    private func eased(_ from: Double, _ to: Double, at moment: Double? = nil) -> Double {
        let part = min(max(((moment ?? time) - from) / (to - from), 0), 1)
        return part * part * (3 - 2 * part)
    }
    private func mix(_ from: Double, _ to: Double, _ amount: Double) -> Double { from + (to - from) * amount }
    private func mix(_ from: CGPoint, _ to: CGPoint, _ amount: Double) -> CGPoint { CGPoint(x: mix(from.x, to.x, amount), y: mix(from.y, to.y, amount)) }

    private func path(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .continuous)
    }
    private func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double, _ color: Color, opacity: Double = 1) {
        context.fill(path(x, y, width, height, radius), with: .color(color.opacity(opacity)))
    }
    private func ring(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double, _ color: Color, line: Double) {
        context.stroke(path(x, y, width, height, radius), with: .color(color), lineWidth: line)
    }
    private func symbol(_ name: String, _ x: Double, _ y: Double, size: Double, _ color: Color, opacity: Double = 1) {
        guard opacity > 0 else { return }
        moved(x, y, opacity: opacity).still("\(name) \(size) \(color)", CGRect(x: -size, y: -size, width: size * 2, height: size * 2)) {
            $0.context.draw(Text(Image(systemName: name)).font(.system(size: size, weight: .semibold)).foregroundStyle(color), at: .zero)
        }
    }
    private func lines(_ x: Double, _ y: Double, _ widths: [Double], step: Double = 6, height: Double = 2.6, opacity: Double = 0.75) {
        // Todas de una vez: son lo que más se repite.
        context.fill(Path { path in
            for (index, width) in widths.enumerated() { path.addRoundedRect(in: CGRect(x: x, y: y + Double(index) * step, width: width, height: height), cornerSize: CGSize(width: 1, height: 1)) }
        }, with: .color(theme.line.opacity(opacity)))
    }
    private func moved(_ x: Double, _ y: Double = 0, scale: Double = 1, opacity: Double = 1, clip: Path? = nil) -> Stage {
        var context = context
        if let clip { context.clip(to: clip) }
        context.translateBy(x: x, y: y)
        context.scaleBy(x: scale, y: scale)
        context.opacity *= opacity
        return Stage(context: context, theme: theme, time: time, scale: scale)
    }

    /// Lo que llena los documentos: se reconoce al moverse mucho mejor que el texto.
    private enum Figure: CaseIterable {
        case circle, square, triangle, disc
        var colors: [Color] {
            let (top, bottom): (UInt32, UInt32) = switch self {
            case .circle: (0x9184FF, 0x5B56D8)
            case .square: (0x62D8FF, 0x3AA9F0)
            case .triangle: (0xFF7350, 0xE5432C)
            case .disc: (0xFF6482, 0xF2364F)
            }
            return [SceneColors.plain(top), SceneColors.plain(bottom)]
        }
    }
    private func figure(_ figure: Figure, _ x: Double, _ y: Double, _ size: Double, opacity: Double = 1) {
        let half = size / 2, frame = CGRect(x: x - half, y: y - half, width: size, height: size)
        let shape = switch figure {
        case .circle, .disc: Path(ellipseIn: frame)
        case .square: path(frame.minX + size * 0.07, frame.minY + size * 0.07, size * 0.86, size * 0.86, size * 0.07)
        case .triangle: Path { path in
            // Con las puntas redondeadas, como las demás.
            let corners = [CGPoint(x: x, y: y - half), CGPoint(x: x + half, y: y + half * 0.86), CGPoint(x: x - half, y: y + half * 0.86)]
            path.move(to: mix(corners[0], corners[1], 0.5))
            for index in 1...3 { path.addArc(tangent1End: corners[index % 3], tangent2End: corners[(index + 1) % 3], radius: size * 0.1) }
            path.closeSubpath()
        }
        }
        var context = context
        context.opacity *= opacity
        context.fill(shape, with: .linearGradient(Gradient(colors: figure.colors), startPoint: CGPoint(x: x, y: y - half), endPoint: CGPoint(x: x, y: y + half)))
    }
    private func card(_ kind: Figure, _ x: Double, _ y: Double, _ size: Double) {
        box(x, y, size, size, size * 0.06, theme.well)
        figure(kind, x + size / 2, y + size / 2, size * 0.68)
    }

    private static let arrow = Path { path in
        path.addLines([.zero, CGPoint(x: 0, y: 16.5), CGPoint(x: 4, y: 12.8), CGPoint(x: 6.8, y: 19), CGPoint(x: 9.8, y: 17.6), CGPoint(x: 7, y: 11.6), CGPoint(x: 12.2, y: 11.6)])
        path.closeSubpath()
    }
    private func pointer(_ point: CGPoint, press: Double = 0) {
        var context = context
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 0.9 - 0.14 * press, y: 0.9 - 0.14 * press)
        context.fill(Self.arrow, with: .color(.black))
        context.stroke(Self.arrow, with: .color(.white), lineWidth: 1.4)
    }
    /// 1 justo al pulsar y 0 al soltar.
    private func press(at moment: Double) -> Double { max(0, 1 - abs(time - moment) / 0.05) }

    // MARK: Lo que se toca

    private static let pad = CGRect(x: 52, y: 30, width: 136, height: 90)

    /// Se posa, aprieta mientras dura cada toque y se levanta. Al moverse deja una estela.
    private func finger(_ touches: [ClosedRange<Double>], _ place: (Double) -> CGPoint) {
        let down = touches.map { eased($0.lowerBound - 0.03, $0.lowerBound, at: time) * (1 - eased($0.upperBound, $0.upperBound + 0.03, at: time)) }.max() ?? 0
        let near = eased(touches[0].lowerBound - 0.13, touches[0].lowerBound - 0.05) * (1 - eased(0.94, 1))
        func dot(_ point: CGPoint, _ radius: Double, _ opacity: Double) {
            context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(theme.accent.opacity(opacity)))
        }
        if down > 0 { for step in (1...9).reversed() { dot(place(time - Double(step) * 0.008), 7.5, 0.13 * down) } }
        dot(place(time), mix(9.5, 7.5, down), near * mix(0.4, 1, down))
    }

    func device(_ scene: GestureScene) {
        switch scene {
        case .trackpad(let zone, _): trackpad(zone)
        case .windows(let held, let key):
            let isHeld = time > 0.1 && time < 0.86, isPressed = Self.tabs.contains { abs(time - $0) < 0.045 }
            // Tan anchas como lo que llevan escrito.
            let first = max(48, Double(held.count) * 17 + 26), second = max(62, Double(key.count) * 11 + 26), start = 120 - (first + second + 12) / 2
            keycap(start, first, held, isDown: isHeld)
            keycap(start + first + 12, second, key, isDown: isPressed)
        case .mouse:
            let side = eased(0.14, 0.36) * (1 - eased(0.46, 0.54)), up = eased(0.64, 0.84) * (1 - eased(0.93, 1))
            mouse(at: CGPoint(x: mix(92, 148, side), y: mix(88, 56, up)), isDown: (time > 0.06 && time < 0.42) || (time > 0.56 && time < 0.92))
        case .middleClick(true):
            outline()
            for index in 0..<3 { finger([0.46...0.54]) { _ in CGPoint(x: 96 + Double(index) * 24, y: index == 1 ? 62 : 70) } }
        case .middleClick(false): mouse(at: CGPoint(x: 120, y: 75), isDown: abs(time - 0.5) < 0.05)
        case .scroll(true, _):
            outline()
            for x in [109.0, 131] { finger([0.14...0.86]) { CGPoint(x: x, y: mix(52, 98, eased(0.18, 0.8, at: $0))) } }
        case .scroll(false, _):
            mouse(at: CGPoint(x: 120, y: 78), isDown: false)
            // El dedo gira la rueda hacia ti.
            finger([0.14...0.86]) { CGPoint(x: 120, y: mix(42, 70, eased(0.18, 0.8, at: $0))) }
        default: break
        }
    }

    private static let tabs = [0.24, 0.44, 0.64]

    private func outline() { ring(Self.pad.minX, Self.pad.minY, Self.pad.width, Self.pad.height, 13, theme.ink, line: 3) }
    private func keycap(_ x: Double, _ width: Double, _ title: String, isDown: Bool) {
        let inset = isDown ? 2.0 : 0
        if isDown { box(x + inset, 51 + inset, width - inset * 2, 48 - inset * 2, 12, theme.accent) }
        ring(x + inset, 51 + inset, width - inset * 2, 48 - inset * 2, 12, isDown ? theme.accent : theme.ink, line: 3)
        let color = isDown ? theme.onAccent : theme.ink
        moved(x + width / 2, 75).still("\(title) \(color)", CGRect(x: -width / 2, y: -16, width: width, height: 32)) {
            $0.context.draw(Text(verbatim: title).font(.system(size: 18, weight: .semibold)).foregroundStyle(color), at: .zero)
        }
    }
    /// Con los dos botones, que es como se usa en Brisa.
    private func mouse(at center: CGPoint, isDown: Bool) {
        let x = center.x - 27, y = center.y - 42, body = path(x, y, 54, 84, 27)
        if isDown {
            var top = context
            top.clip(to: body)
            top.fill(Path(CGRect(x: x, y: y, width: 54, height: 34)), with: .color(theme.accent))
        }
        context.stroke(Path { $0.move(to: CGPoint(x: x, y: y + 34)); $0.addLine(to: CGPoint(x: x + 54, y: y + 34)); $0.move(to: CGPoint(x: center.x, y: y)); $0.addLine(to: CGPoint(x: center.x, y: y + 34)) },
                       with: .color(theme.ink), lineWidth: 2)
        context.stroke(body, with: .color(theme.ink), lineWidth: 3)
        box(center.x - 4, y + 9, 8, 16, 4, theme.ink)
    }

    /// El dedo en su sitio: por el borde, en la esquina o desde el borde hacia el centro.
    private func trackpad(_ zone: TrackpadZone) {
        outline()
        let pad = Self.pad.insetBy(dx: 13, dy: 13), long = pad.insetBy(dx: 8, dy: 4)
        switch zone {
        case .edge(let edge):
            let (from, to): (CGPoint, CGPoint) = switch edge {
            case .left: (CGPoint(x: pad.minX, y: long.maxY), CGPoint(x: pad.minX, y: long.minY))
            case .right: (CGPoint(x: pad.maxX, y: long.maxY), CGPoint(x: pad.maxX, y: long.minY))
            case .top: (CGPoint(x: long.minX, y: pad.minY), CGPoint(x: long.maxX, y: pad.minY))
            case .bottom: (CGPoint(x: long.minX, y: pad.maxY), CGPoint(x: long.maxX, y: pad.maxY))
            }
            finger([0.14...0.88]) { mix(from, to, slide(at: $0)) }
        case .corner(let corner):
            let point = CGPoint(x: corner == .topLeft || corner == .bottomLeft ? pad.minX + 3 : pad.maxX - 3, y: corner == .topLeft || corner == .topRight ? pad.minY + 3 : pad.maxY - 3)
            finger([0.17...0.22, 0.32...0.37]) { _ in point }
        case .flick(let edge):
            let from: CGPoint = switch edge {
            case .left: CGPoint(x: pad.minX - 4, y: pad.midY)
            case .right: CGPoint(x: pad.maxX + 4, y: pad.midY)
            case .top: CGPoint(x: pad.midX, y: pad.minY - 4)
            case .bottom: CGPoint(x: pad.midX, y: pad.maxY + 4)
            }
            finger([0.16...0.4]) { mix(from, CGPoint(x: pad.midX, y: pad.midY), eased(0.2, 0.4, at: $0)) }
        }
    }

    // MARK: El Mac en pequeño

    /// Lo que lleva recorrido el dedo por el borde.
    private func slide(at moment: Double) -> Double { eased(0.18, 0.82, at: moment) }
    private var slide: Double { slide(at: time) }
    /// Lo que hace un toque, después del segundo.
    private var done: Double { eased(0.4, 0.6) }

    private static let dock: [Color] = [0x1E8FFF, 0xFFA51E, 0xFF4B6B, 0x23C552, 0xFFCC12, 0xF4F6FA, 0x5CC8FA, 0x7A72E8, 0x6E7480, 0x2FBF4F, 0xA3A9B2].map(SceneColors.plain)

    private func wallpaper() {
        context.fill(Path(CGRect(x: 0, y: 0, width: 240, height: 150)), with: .linearGradient(Gradient(colors: [theme.wallTop, theme.wallBottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 150)))
    }
    /// Lo que nunca se mueve; se dibuja una vez, debajo de lo demás.
    func desk() {
        wallpaper()
        box(0, 0, 240, 5, 0, theme.bar, opacity: 0.55)
        dock()
    }
    private func dock() {
        box(47, 133, 146, 14, 4, theme.bar, opacity: 0.35)
        for (index, color) in Self.dock.enumerated() { box(50 + Double(index) * 12.9, 135, 10.6, 10.6, 2.6, color) }
    }

    /// La ventana y, recortado dentro y con el origen en su esquina, lo que lleva.
    private func window(_ x: Double, _ y: Double, _ width: Double, _ height: Double, bar: Double = 6, _ content: (Stage) -> Void = { _ in }) {
        box(x - 1.5, y, width + 3, height + 3, 5, .black, opacity: 0.16)
        let shape = path(x, y, width, height, 4)
        context.fill(shape, with: .color(theme.pane))
        content(moved(0, clip: shape).moved(x, y, clip: Path(CGRect(x: x, y: y + bar, width: width, height: height - bar))))
        moved(0, clip: shape).box(x, y, width, bar, 0, theme.bar)
    }
    /// La de siempre: grande, en medio y por encima del Dock.
    private func main(bar: Double = 6, _ content: (Stage) -> Void) { window(33, 13, 174, 113, bar: bar, content) }

    /// Una página de 112 de ancho que se repite cada 216: hay por dónde seguir hacia los dos lados.
    private static let pageHeight = 216.0
    private func article() { still("article", CGRect(x: 0, y: 0, width: 112, height: 216)) { $0.drawArticle() } }
    private func drawArticle() {
        lines(0, 0, [82, 66], step: 6, height: 3.4, opacity: 1)
        lines(0, 16, [53, 53, 40]); lines(59, 16, [53, 53, 46])
        for (index, kind) in [Figure.circle, .square, .triangle].enumerated() { card(kind, Double(index) * 39.5, 38, 33) }
        lines(0, 79, [53, 53, 34]); lines(59, 79, [53, 46, 53])
        for (index, kind) in [Figure.disc, .square, .circle].enumerated() {
            let y = 101 + Double(index) * 38, isLeft = index % 2 == 0
            card(kind, isLeft ? 0 : 79, y, 33)
            lines(isLeft ? 40 : 0, y + 3, [72, 60, 72, 44, 66])
        }
    }
    private func documentWindow() { main { $0.moved(31, 14).article() } }

    /// La barra de un navegador, de 14 de alto, con la dirección.
    private func toolbar(_ width: Double) {
        box(0, 0, width, 14, 0, theme.bar)
        for index in 0..<3 { box(5 + Double(index) * 10, 4, 6.5, 6.5, 1.5, theme.line, opacity: 0.25) }
        box(40, 4, width - 48, 6.5, 2, theme.line, opacity: 0.18)
    }
    /// Un programa de dibujo: miniaturas y un lienzo.
    private func canvas(_ width: Double, _ height: Double, _ draw: (Stage) -> Void) {
        box(0, 0, 32, height, 0, theme.bar, opacity: 0.45)
        for index in 0..<5 { box(6, 11 + Double(index) * 25, 20, 20, 2, theme.well) }
        ring(5.5, 10.5, 21, 21, 2.5, theme.accent, line: 1.4)
        box(40, 12, width - 48, height - 20, 2, theme.well)
        draw(moved(40 + (width - 48) / 2, 12 + (height - 20) / 2, clip: Path(CGRect(x: 40, y: 12, width: width - 48, height: height - 20))))
    }
    private func pair(_ size: Double) {
        figure(.circle, -size * 0.24, size * 0.16, size)
        figure(.disc, size * 0.26, -size * 0.18, size)
    }
    /// Ventanas pequeñas y distintas entre sí, para saber cuál es cuál.
    private func small(_ index: Int, _ x: Double, _ y: Double, _ width: Double, _ height: Double) {
        let margin = 2.0
        moved(x, y).still("window \(index) \(width)×\(height)", CGRect(x: -margin, y: 0, width: width + margin * 2, height: height + 4)) { $0.drawSmall(index, 0, 0, width, height) }
    }
    private func drawSmall(_ index: Int, _ x: Double, _ y: Double, _ width: Double, _ height: Double) {
        window(x, y, width, height) { inside in
            switch index {
            case 0: inside.moved(width / 2 - 40 * height / 74, 12, scale: 80.0 / 112 * height / 74).article()
            case 1: inside.moved(0, scale: height / 113).canvas(width * 113 / height, 113) { $0.pair(52) }
            case 2:
                inside.box(width * 0.1, height * 0.2, width * 0.8, height * 0.64, 2, theme.well)
                inside.figure(.square, width / 2, height * 0.52, height * 0.44)
            default:
                for (index, kind) in [Figure.triangle, .circle].enumerated() {
                    let y = height * (0.2 + 0.38 * Double(index)), size = height * 0.3
                    inside.card(kind, width * 0.09, y, size)
                    inside.lines(width * 0.09 + size + 5, y + 3, [0.42, 0.34, 0.38].map { $0 * width }, step: height * 0.085)
                }
            }
        }
    }

    // MARK: Lo que pasa en la pantalla

    func screen(_ scene: GestureScene) {
        switch scene {
        case .notes(let onLeft): notes(onLeft)
        case .pocket(let onLeft): pocket(onLeft)
        case .clipboard(let onLeft): clipboard(onLeft)
        case .trackpad(let zone, .slide(let action)): slid(action, on: zone)
        case .trackpad(_, .tap(let action)): tapped(action)
        case .trackpad(_, .off): documentWindow()
        case .windows:
            let leave = eased(0.86, 0.97)
            small(0, 24, 14, 132, 88)
            moved(0, opacity: leave).small(3, 68, 30, 142, 95)
            moved(0, opacity: eased(0.12, 0.18) * (1 - leave)).switcher(at: Self.tabs.reduce(0) { $0 + eased($1 - 0.02, $1 + 0.05) })
        case .mouse: if time < 0.55 { desktops(eased(0.14, 0.4)) } else { spread(eased(0.64, 0.88)) }
        case .middleClick: link()
        case .scroll(_, let follows): page((follows ? 1 : -1) * eased(0.18, 0.8))
        case .menuBar: menuBar()
        }
    }

    private func slid(_ action: EdgeActions.Slide, on zone: TrackpadZone) {
        switch action {
        case .volume:
            documentWindow()
            meter("speaker.wave.3.fill", mix(0.2, 0.85, slide))
        case .brightness:
            documentWindow()
            box(0, 0, 240, 150, 0, .black, opacity: 0.62 * (1 - slide))
            meter("sun.max.fill", mix(0.15, 0.95, slide))
        case .keyboardLight: keyboard(slide)
        case .seek: player(at: mix(0.1, 0.85, slide), isPlaying: true)
        case .track: covers(eased(0.34, 0.54))
        case .tabs: tabs(at: stepped(3))
        case .windows:
            small(0, 24, 14, 132, 88)
            switcher(at: stepped(2))
        case .desktop: desktops(eased(0.34, 0.6))
        // Por los lados, como con dos dedos; arriba y abajo, hacia la derecha avanza.
        case .scroll: page(zone.isSide && !EdgeControl.isNatural() ? slide : -slide)
        case .undo:
            main { $0.canvas(174, 113) { inside in
                for (index, piece) in [(Figure.circle, -34.0, 14.0, 44.0), (.square, 4, -16, 40), (.triangle, 34, 16, 40), (.disc, -30, -26, 24)].enumerated() {
                    let shown = index == 0 ? 1 : eased(0.14 + Double(index) * 0.17, 0.2 + Double(index) * 0.17)
                    inside.figure(piece.0, piece.1, piece.2, piece.3 * mix(0.7, 1, shown), opacity: shown)
                }
            } }
        case .clips:
            let place = (slide * 5).rounded(), pasted = eased(0.9, 0.97)
            main { inside in
                inside.moved(31, 14).article()
                inside.box(31, 14, 112 * pasted, 15, 3, theme.accent, opacity: 0.4)
            }
            moved(0, opacity: 1 - eased(0.88, 0.93)).clipStrip(at: place)
        case .timer:
            documentWindow()
            box(66, 46, 108, 56, 12, theme.bar)
            ring(66, 46, 108, 56, 12, theme.line.opacity(0.3), line: 0.8)
            box(106, 54, 28, 8, 3, theme.line)
            box(100, 66, 40, 4, 2, theme.line, opacity: 0.5)
            // La regla pasa bajo la marca, de una raya larga en una.
            let along = (slide * 20).rounded() * 7
            let window = moved(0, clip: path(72, 74, 96, 24, 2))
            for index in 0..<34 {
                let isLong = index % 4 == 0
                window.box(119 + Double(index) * 7 - along, 78, 2, isLong ? 12 : 7, 1, theme.line, opacity: isLong ? 0.9 : 0.45)
            }
            box(118, 75, 4, 20, 2, theme.accent)
        case .cursor:
            main { inside in
                inside.lines(20, 22, [90, 70], height: 4, opacity: 1)
                let rows = 5, columns = 9
                let row = zone.isSide ? 4 - (slide * 4).rounded() : 2, column = zone.isSide ? 6 : (slide * Double(columns)).rounded()
                for letter in 0..<columns { inside.lines(20 + Double(letter) * 15, 41, Array(repeating: 11, count: rows), step: 13, height: 5, opacity: 0.7) }
                inside.box(17 + column * 15, 37.5 + row * 13, 2.4, 12, 1, theme.accent)
            }
        }
    }

    /// Lo copiado: una ficha grande entre las demás, que son tiras.
    private func clipStrip(at place: Double) {
        box(30, 42, 180, 66, 10, theme.bar)
        ring(30, 42, 180, 66, 10, theme.line.opacity(0.3), line: 0.8)
        let tints: [Note.Tint] = [.blue, .amber, .green, .blue, .amber, .green]
        var x = 42.0
        for (index, tint) in tints.enumerated() {
            let isChosen = Double(index) == place, width = isChosen ? 76.0 : 11
            box(x, isChosen ? 51 : 56, width, isChosen ? 48 : 38, isChosen ? 6 : 3, theme.color(tint))
            if isChosen { for (row, length) in [48.0, 56, 34].enumerated() { box(x + 10, 62 + Double(row) * 10, length, 4.5, 2, .white, opacity: 0.85) } }
            x += width + 5
        }
    }

    private func tapped(_ action: EdgeActions.Tap) {
        switch action {
        case .playPause: player(at: 0.3 + 0.35 * min(time, 0.42), isPlaying: time < 0.42)
        case .next: covers(done)
        case .previous: covers(-done)
        case .mute:
            documentWindow()
            meter(time < 0.42 ? "speaker.wave.3.fill" : "speaker.slash.fill", 0.7 * (1 - done))
        case .lastWindow:
            let away = sin(done * .pi) * 30
            let back = { small(1, 26 - away, 14, 126, 84) }, front = { small(0, 88 + away, 40, 126, 84) }
            if done < 0.5 { front(); back() } else { back(); front() }
        case .missionControl: spread(done)
        case .lockScreen:
            documentWindow()
            let over = moved(0, opacity: done)
            over.wallpaper()
            over.symbol(done < 0.6 ? "lock.open.fill" : "lock.fill", 120, 70, size: 36, .white)
            over.box(90, 104, 60, 9, 4.5, .white, opacity: 0.35)
        case .notes:
            documentWindow()
            edgeBar(out: eased(0.4, 0.56), false)
        }
    }

    /// Un paso cada vez, repartidos por el recorrido del dedo.
    private func stepped(_ count: Int) -> Double {
        (1...count).reduce(0) { total, index in
            let at = 0.2 + 0.56 * Double(index) / Double(count + 1)
            return total + eased(at, at + 0.09)
        }
    }

    /// El aviso de macOS, arriba a la derecha.
    private func meter(_ name: String, _ amount: Double) {
        box(126, 10, 108, 27, 9, theme.bar)
        ring(126, 10, 108, 27, 9, theme.line.opacity(0.3), line: 0.8)
        symbol(name, 141, 23.5, size: 12, theme.line)
        box(155, 21, 70, 5, 2.5, theme.line, opacity: 0.25)
        if amount > 0.02 { box(155, 21, 70 * amount, 5, 2.5, theme.accent) }
    }
    private func keyboard(_ light: Double) {
        box(0, 0, 240, 150, 0, theme.bar)
        for row in 0..<5 {
            // Cada fila llega de lado a lado, con las teclas grandes donde van.
            let widths: [Double] = [Array(repeating: 1, count: 12), [1.5] + Array(repeating: 1, count: 10) + [0.5], [1.8] + Array(repeating: 1, count: 9) + [1.2],
                                    [2.2] + Array(repeating: 1, count: 8) + [1.8], [1, 1, 1.3, 5.4, 1.3, 1, 1]][row]
            let unit = (212 - 4 * Double(widths.count - 1)) / widths.reduce(0, +)
            var x = 14.0
            for width in widths {
                let y = 15 + Double(row) * 25, size = width * unit
                box(x - 1.2, y - 1.2, size + 2.4, 23.4, 4.6, theme.accent, opacity: 0.75 * light)
                box(x, y, size, 21, 3.6, theme.well)
                box(x + size / 2 - 3, y + 8.5, 6, 4, 1.5, theme.accent, opacity: mix(0.12, 1, light))
                x += size + 4
            }
        }
    }
    private func player(at place: Double, isPlaying: Bool) {
        main { inside in
            inside.box(0, 0, 174, 113, 0, theme.well)
            // La película avanza con la barra.
            inside.figure(.circle, mix(30, 130, place), 52, 46)
            inside.figure(.triangle, mix(140, 50, place), 62, 34)
            inside.box(0, 88, 174, 25, 0, theme.bar, opacity: 0.8)
            inside.symbol(isPlaying ? "pause.fill" : "play.fill", 14, 100.5, size: 10, theme.line)
            inside.box(28, 98.5, 134, 4, 2, theme.line, opacity: 0.3)
            inside.box(28, 98.5, 134 * place, 4, 2, theme.accent)
            inside.box(24 + 134 * place, 96.5, 8, 8, 4, .white)
            let shown = isPlaying ? 0 : done
            inside.box(70, 34, 34, 34, 17, .black, opacity: 0.55 * shown)
            inside.symbol("pause.fill", 87, 51, size: 16, .white, opacity: shown)
        }
    }
    /// Las carátulas pasan una vez, por mucho que se deslice.
    private func covers(_ move: Double) {
        main { inside in
            for (index, kind) in [Figure.triangle, .square, .circle, .disc, .triangle].enumerated() {
                let away = Double(index) - 2 - move, near = min(abs(away), 1), size = mix(58, 40, near)
                inside.moved(0, opacity: mix(1, 0.6, near)).card(kind, 87 + away * 62 - size / 2, 46 - size / 2, size)
            }
            inside.lines(62, 84, [50], height: 4, opacity: 1)
            inside.lines(70, 93, [34])
        }
    }
    private func tabs(at place: Double) {
        main(bar: 15) { inside in
            for (index, kind) in Figure.allCases.enumerated() {
                let page = inside.moved((Double(index) - place) * 174)
                page.card(kind, 20, 30, 62)
                page.lines(94, 34, [60, 52, 60, 38, 56, 30], step: 9, height: 3.6)
            }
        }
        for index in 0..<4 { box(38 + Double(index) * 41.5, 17, 38.5, 8, 2, theme.line, opacity: 0.18) }
        box(38 + place * 41.5, 17, 38.5, 8, 2, theme.accent)
    }
    private func desktops(_ move: Double) {
        // Van con la mano: hacia la derecha viene el de la izquierda. El Dock no se mueve: solo cambian las ventanas.
        moved(250 * move).documentWindow()
        let next = moved(-250 * (1 - move))
        next.small(1, 24, 16, 124, 82)
        next.small(3, 112, 50, 106, 74)
    }
    private func spread(_ amount: Double) {
        let places = [(CGPoint(x: 30, y: 14), CGPoint(x: 24, y: 14)), (CGPoint(x: 92, y: 12), CGPoint(x: 128, y: 14)),
                      (CGPoint(x: 42, y: 50), CGPoint(x: 24, y: 74)), (CGPoint(x: 84, y: 40), CGPoint(x: 128, y: 74))]
        for (index, (from, to)) in places.enumerated() {
            let place = mix(from, to, amount)
            // Cambian de tamaño a cada paso: no hay nada que guardar.
            drawSmall(index, place.x, place.y, mix(116, 88, amount), mix(76, 54, amount))
        }
    }
    private func switcher(at place: Double) {
        box(12, 42, 216, 62, 10, theme.bar)
        ring(12, 42, 216, 62, 10, theme.line.opacity(0.3), line: 0.8)
        for index in 0..<4 { small(index, 21 + Double(index) * 51, 56, 45, 34) }
        ring(17.5 + place * 51, 52.5, 52, 41, 6, theme.accent, line: 3)
    }
    /// `way`: de -1 a 1, lo que se mueve la página; hacia abajo si es positivo.
    private func page(_ way: Double) {
        main(bar: 14) { inside in
            for copy in -1...1 { inside.moved(31, 22 + way * 101 + Double(copy) * Self.pageHeight).article() }
            inside.box(168, mix(54, 28, way), 2.6, 26, 1.3, theme.line, opacity: 0.6)
        }
        moved(33, 13).toolbar(174)
    }
    private func link() {
        let open = eased(0.54, 0.7)
        main(bar: 15) { inside in
            inside.lines(20, 28, [82, 66], height: 3.6, opacity: 1)
            inside.lines(20, 46, [134, 120, 134], step: 7)
            inside.box(20, 70, 70, 5, 2, theme.accent)
            inside.box(20, 77, 70, 1.2, 0.6, theme.accent)
            inside.card(.square, 118, 68, 36)
            inside.lines(20, 85, [88, 76, 88], step: 7)
        }
        box(38, 17, 50, 8, 2, theme.line, opacity: 0.35)
        if open > 0 { box(91, 17, 50 * open, 8, 2, theme.accent) }
        pointer(mix(CGPoint(x: 176, y: 108), CGPoint(x: 92, y: 86), eased(0.08, 0.36)), press: press(at: 0.5))
    }
    private func menuBar() {
        let near = eased(0.08, 0.36), out = eased(0.48, 0.66)
        window(40, 38, 160, 88) { $0.moved(24, 14).article() }
        box(0, 0, 240, 22, 0, theme.bar)
        symbol("apple.logo", 13, 11, size: 11, theme.line)
        lines(26, 9, [22], height: 4)
        lines(54, 9, [18], height: 4)
        // Los escondidos salen entre la flecha y los de siempre.
        let hidden = ["cloud.fill", "bell.fill", "paperplane.fill"], shift = 57 * out
        for (index, name) in hidden.enumerated() { symbol(name, 172 - shift + Double(index + 1) * 19, 11, size: 11, theme.accent, opacity: out) }
        symbol("chevron.left", 172 - shift, 11, size: 11, theme.line)
        for (index, name) in ["wifi", "battery.75percent"].enumerated() { symbol(name, 192 + Double(index) * 25, 11, size: 11, theme.line) }
        // La flecha se aparta al pulsarla; el puntero se queda donde estaba.
        pointer(mix(CGPoint(x: 100, y: 96), CGPoint(x: 171, y: 11), near), press: press(at: 0.44))
    }

    // MARK: Notas y Bolsillo

    private static let notes: [Note.Tint] = [.amber, .blue, .green]

    /// Las medidas son para el lado derecho; esto las pasa al izquierdo.
    private func side(_ x: Double, _ width: Double = 0, _ onLeft: Bool) -> Double { onLeft ? 240 - x - width : x }

    /// La barra del borde: un punto por nota, el bolsillo y el portapapeles. En reposo, rayas.
    private func edgeBar(out: Double, pointed: Int? = nil, _ onLeft: Bool) {
        let x = side(mix(236, 220, out), 30, onLeft), step = 13.0, top = 41.0
        box(x, top, 30, 5 * step + 6, 7, theme.pane)
        for index in 0..<5 {
            let y = top + 3 + (Double(index) + 0.5) * step, middle = side(mix(246, 230, out), 0, onLeft), mark = side(237.2, 1.8, onLeft), color = index < 3 ? theme.color(Self.notes[index]) : theme.line
            if pointed == index { box(middle - 6, y - 6, 12, 12, 3.5, theme.line, opacity: 0.22 * out) }
            if index < 3 { box(middle - 2.8, y - 2.8, 5.6, 5.6, 2.8, color, opacity: out) } else { symbol(index == 3 ? "tray" : "clipboard", middle, y, size: 7, color, opacity: out) }
            let height = index < 3 ? 8.0 : 3.5
            box(mark, y - height / 2, 1.8, height, 0.9, color, opacity: 1 - out)
        }
    }
    /// La tarjeta con su barra; `showing` es lo que enseña, en el mismo orden que en el borde. Devuelve dónde está.
    private func edgeCard(_ out: Double, showing: Int, _ onLeft: Bool) -> Double {
        let width = 104.0, x = side(mix(244, 130, out), width, onLeft)
        box(x, 16, width, 110, 12, theme.pane)
        box(x + 7, 22, width - 14, 13, 4.5, theme.line, opacity: 0.14)
        var at = x + 9
        for index in 0..<5 {
            let isOpen = index == showing, wide = isOpen ? 36.0 : 12
            if index == 3 { at = x + width - 9 - (showing > 2 ? 48 : 24) }
            if isOpen {
                box(at, 23.5, wide, 10, 3.5, theme.pane)
                box(at + 13, 27, 18, 3, 1.5, theme.line, opacity: 0.85)
            }
            if index < 3 { box(at + 3.6, 26.1, 4.8, 4.8, 2.4, theme.color(Self.notes[index])) } else { symbol(index == 3 ? "tray" : "clipboard", at + 6, 28.5, size: 6.5, theme.line) }
            at += wide
        }
        return x
    }

    private func notes(_ onLeft: Bool) {
        window(side(16, 112, onLeft), 16, 112, 108) { $0.moved(12, 14, scale: 0.79).article() }
        let near = eased(0.06, 0.32), open = eased(0.58, 0.8)
        edgeBar(out: eased(0.26, 0.42) * (1 - open), pointed: time > 0.3 ? 1 : nil, onLeft)
        let x = edgeCard(open, showing: 1, onLeft)
        lines(x + 10, 42, [44], height: 4, opacity: 1)
        for (index, width) in [56.0, 40, 50].enumerated() {
            let y = 55 + Double(index) * 18
            if index == 0 { box(x + 10, y, 11, 11, 3, theme.accent) } else { ring(x + 10, y, 11, 11, 3, theme.line.opacity(0.6), line: 1.4) }
            lines(x + 27, y + 4, [width], height: 3.4)
        }
        pointer(CGPoint(x: side(mix(96, 222, near), 0, onLeft), y: mix(122, 61, near)), press: press(at: 0.54))
    }

    private func pocket(_ onLeft: Bool) {
        // De una carpeta, que es de donde se arrastran.
        window(side(16, 112, onLeft), 16, 112, 108) { inside in
            for index in [0, 1, 2, 5] { inside.moved(0, opacity: 0.45).card(Figure.allCases[index % 4], 12 + Double(index % 3) * 32, 16 + Double(index / 3) * 42, 25) }
        }
        let carry = eased(0.1, 0.56), out = eased(0.34, 0.52), drop = eased(0.62, 0.7), leave = eased(0.74, 0.92)
        edgeBar(out: eased(0.2, 0.34) * (1 - eased(0.4, 0.48)), pointed: 3, onLeft)
        let x = edgeCard(out, showing: 3, onLeft)
        // Mientras lleva algo encima, el bolsillo se marca.
        if drop < 1, out > 0 { ring(side(mix(244, 130, out), 104, onLeft) + 1.2, 17.2, 101.6, 107.6, 11, theme.accent, line: 2.4) }
        let hand = CGPoint(x: mix(60, 196, carry), y: mix(94, 76, carry))
        for (index, kind) in [(1, Figure.square), (0, .circle)] {
            // Van juntos y, al soltarlos, cada uno a su sitio.
            let stacked = CGPoint(x: side(hand.x, 0, onLeft) - 14 + Double(index) * 6, y: hand.y - 18 - Double(index) * 6), placed = CGPoint(x: x + 14 + Double(index) * 40, y: 50)
            let place = mix(stacked, placed, drop)
            ring(place.x, place.y, 30, 30, 2, theme.line.opacity(0.4), line: 1)
            card(kind, place.x, place.y, 30)
        }
        pointer(CGPoint(x: side(mix(hand.x, 132, leave), 0, onLeft), y: mix(hand.y, 114, leave)))
    }

    private func clipboard(_ onLeft: Bool) {
        let near = eased(0.04, 0.22), open = eased(0.36, 0.5) * (1 - eased(0.78, 0.9)), pasted = eased(0.9, 0.97)
        window(side(16, 112, onLeft), 16, 112, 108) { inside in
            inside.lines(12, 18, [74, 86, 62])
            inside.box(12, 42, 84 * pasted, 14, 3, theme.accent)
            inside.lines(12, 64, [80, 52])
        }
        edgeBar(out: eased(0.16, 0.28) * (1 - eased(0.36, 0.42)), pointed: time > 0.2 ? 4 : nil, onLeft)
        let x = edgeCard(open, showing: 4, onLeft)
        let isPicked = time > 0.68
        if isPicked { box(x + 6, 67, 92, 24, 5, theme.accent, opacity: 0.35) }
        for (index, width) in [50.0, 42, 48].enumerated() {
            let y = 44 + Double(index) * 27
            box(x + 11, y + 1, 13, 13, 3, index == 1 ? theme.accent : theme.line, opacity: index == 1 ? 1 : 0.5)
            lines(x + 30, y + 3, [width, width * 0.6])
        }
        let tabPoint = mix(CGPoint(x: 96, y: 122), CGPoint(x: 228, y: 100), near)
        let hand = mix(tabPoint, CGPoint(x: 190, y: 80), eased(0.5, 0.64))
        pointer(CGPoint(x: side(hand.x, 0, onLeft), y: hand.y), press: max(press(at: 0.34), press(at: 0.7)))
    }
}

private extension TrackpadZone {
    var isSide: Bool { self == .edge(.left) || self == .edge(.right) }
}
