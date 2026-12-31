import SwiftUI

/// Dibuja las escenas de «cómo se usa» en un instante, de 0 a 1. La pantalla y el trackpad miden 240 × 140; lo que se toca, 240 × 84.
@MainActor struct Stage {
    let context: GraphicsContext, theme: Theme, time: Double

    // MARK: Piezas

    /// Qué parte de `from`…`to` ha pasado, con salida y llegada suaves.
    private func eased(_ from: Double, _ to: Double) -> Double {
        let part = min(max((time - from) / (to - from), 0), 1)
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
    private func ring(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double, _ color: Color, line: Double = 2) {
        context.stroke(path(x, y, width, height, radius), with: .color(color), lineWidth: line)
    }
    private func dot(_ point: CGPoint, _ radius: Double, _ color: Color, opacity: Double = 1) {
        context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(color.opacity(opacity)))
    }
    private func symbol(_ name: String, _ x: Double, _ y: Double, size: Double, _ color: Color, opacity: Double = 1) {
        context.draw(Text(Image(systemName: name)).font(.system(size: size, weight: .semibold)).foregroundStyle(color.opacity(opacity)), at: CGPoint(x: x, y: y))
    }
    private func lines(_ x: Double, _ y: Double, _ widths: [Double], step: Double = 14, _ color: Color = Palette.muted, opacity: Double = 0.35) {
        for (index, width) in widths.enumerated() { box(x, y + Double(index) * step, width, 5, 2.5, color, opacity: opacity) }
    }
    private func moved(_ x: Double, _ y: Double = 0, opacity: Double = 1, clip: Path? = nil) -> Stage {
        var context = context
        if let clip { context.clip(to: clip) }
        context.translateBy(x: x, y: y)
        context.opacity *= opacity
        return Stage(context: context, theme: theme, time: time)
    }
    /// Una ventana con su barra; sin `tint`, con texto.
    private func window(_ x: Double, _ y: Double, _ width: Double, _ height: Double, tint: Color? = nil) {
        box(x, y, width, height, 8, tint ?? theme.card)
        ring(x + 0.5, y + 0.5, width - 1, height - 1, 7.5, theme.ground, line: 1)
        let ink = tint == nil ? Palette.muted : theme.onAccent
        for index in 0..<3 { dot(CGPoint(x: x + 9 + Double(index) * 7, y: y + 9), 2, ink, opacity: 0.5) }
        lines(x + 9, y + 22, [0.62, 0.8, 0.5].prefix(Int((height - 22) / 11)).map { $0 * (width - 18) }, step: 11, ink)
    }
    private static let arrow = Path { path in
        path.addLines([.zero, CGPoint(x: 0, y: 16.5), CGPoint(x: 4, y: 12.8), CGPoint(x: 6.8, y: 19), CGPoint(x: 9.8, y: 17.6), CGPoint(x: 7, y: 11.6), CGPoint(x: 12.2, y: 11.6)])
        path.closeSubpath()
    }
    private func pointer(_ point: CGPoint, press: Double = 0) {
        var context = context
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 1 - 0.14 * press, y: 1 - 0.14 * press)
        context.fill(Self.arrow, with: .color(.black))
        context.stroke(Self.arrow, with: .color(.white), lineWidth: 1.4)
    }
    /// 1 justo al pulsar y 0 al soltar.
    private func press(at moment: Double) -> Double { max(0, 1 - abs(time - moment) / 0.05) }
    private func finger(_ point: CGPoint, press: Double = 1) {
        dot(point, 15 - press * 2, theme.accent, opacity: 0.28 * mix(0.4, 1, press))
        dot(point, 9 - press, theme.accent, opacity: mix(0.45, 1, press))
    }

    // MARK: Lo que se toca

    func device(_ scene: GestureScene) {
        switch scene {
        case .trackpad(let zone, _): trackpad(zone)
        case .windows(let held, let key):
            let isHeld = time > 0.1 && time < 0.86, isPressed = Self.tabs.contains { abs(time - $0) < 0.045 }
            // Tan anchas como lo que llevan escrito.
            let first = max(46, Double(held.count) * 16 + 24), second = max(58, Double(key.count) * 10 + 24), start = 120 - (first + second + 10) / 2
            keycap(start, first, held, isDown: isHeld)
            keycap(start + first + 10, second, key, isDown: isPressed)
        case .mouse:
            let side = eased(0.14, 0.36) * (1 - eased(0.46, 0.54)), up = eased(0.64, 0.84)
            let isDown = (time > 0.06 && time < 0.42) || time > 0.56
            mouse(at: CGPoint(x: mix(98, 142, side), y: mix(51, 33, up)), left: isDown, right: isDown)
        case .middleClick(true):
            slab()
            let down = press(at: 0.5)
            for index in 0..<3 { finger(CGPoint(x: 96 + Double(index) * 24, y: index == 1 ? 34 : 40), press: down) }
        case .middleClick(false):
            let down = abs(time - 0.5) < 0.06
            mouse(at: CGPoint(x: 120, y: 42), left: down, right: down)
        case .scroll(true, _):
            slab()
            let y = mix(24, 60, eased(0.15, 0.85))
            for x in [108.0, 132] { finger(CGPoint(x: x, y: y)) }
        case .scroll(false, _):
            mouse(at: CGPoint(x: 120, y: 42), left: false, right: false)
            // El dedo gira la rueda hacia ti.
            finger(CGPoint(x: 120, y: mix(16, 34, eased(0.15, 0.85))))
        default: break
        }
    }

    private static let tabs = [0.24, 0.44, 0.64]

    private func slab() {
        box(50, 0, 140, 84, 12, theme.track)
        ring(50.5, 0.5, 139, 83, 11.5, Palette.muted.opacity(0.35), line: 1)
    }
    private func keycap(_ x: Double, _ width: Double, _ title: String, isDown: Bool) {
        let y = isDown ? 25.0 : 22
        box(x, 27, width, 40, 9, theme.track)
        box(x, y, width, 38, 9, isDown ? theme.accent : theme.card)
        context.draw(Text(verbatim: title).font(.system(size: 16, weight: .semibold)).foregroundStyle(isDown ? theme.onAccent : Palette.ink), at: CGPoint(x: x + width / 2, y: y + 19))
    }
    private func mouse(at center: CGPoint, left: Bool, right: Bool) {
        let x = center.x - 21, y = center.y - 32, body = path(x, y, 42, 64, 21)
        context.fill(body, with: .color(theme.card))
        for (isDown, side) in [(left, x), (right, x + 21)] where isDown {
            var half = context
            half.clip(to: body)
            half.fill(Path(CGRect(x: side, y: y, width: 21, height: 26)), with: .color(theme.accent))
        }
        context.stroke(Path { $0.move(to: CGPoint(x: x, y: y + 26)); $0.addLine(to: CGPoint(x: x + 42, y: y + 26)); $0.move(to: CGPoint(x: center.x, y: y)); $0.addLine(to: CGPoint(x: center.x, y: y + 26)) },
                       with: .color(theme.chip), lineWidth: 2)
        context.stroke(body, with: .color(Palette.muted.opacity(0.35)), lineWidth: 1)
        box(center.x - 3, y + 8, 6, 12, 3, left && right ? theme.onAccent : Palette.muted)
    }

    /// El dedo en su sitio: por el borde, en la esquina o desde el borde hacia el centro.
    private func trackpad(_ zone: TrackpadZone) {
        let near = 17.0
        switch zone {
        case .edge(let edge):
            let (from, to): (CGPoint, CGPoint) = switch edge {
            case .left: (CGPoint(x: near, y: 112), CGPoint(x: near, y: 28))
            case .right: (CGPoint(x: 240 - near, y: 112), CGPoint(x: 240 - near, y: 28))
            case .top: (CGPoint(x: 32, y: near), CGPoint(x: 208, y: near))
            case .bottom: (CGPoint(x: 32, y: 140 - near), CGPoint(x: 208, y: 140 - near))
            }
            context.stroke(Path { $0.move(to: from); $0.addLine(to: to) }, with: .color(theme.accent.opacity(0.25)), style: .init(lineWidth: 10, lineCap: .round))
            finger(mix(from, to, slide), press: eased(0, 0.12))
        case .corner(let corner):
            let point = CGPoint(x: corner == .topLeft || corner == .bottomLeft ? 24 : 216, y: corner == .topLeft || corner == .topRight ? 24 : 116)
            box(point.x - 18, point.y - 18, 36, 36, 11, theme.accent, opacity: 0.2)
            for start in [0.18, 0.34] where time > start && time < start + 0.2 {
                let wave = (time - start) / 0.2, radius = 12 + 22 * wave
                context.stroke(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(theme.accent.opacity(1 - wave)), lineWidth: 2.5)
            }
            finger(point, press: time > 0.5 ? 1 : max(press(at: 0.18), press(at: 0.34)))
        case .flick(let edge):
            let (from, to): (CGPoint, CGPoint) = switch edge {
            case .left: (CGPoint(x: near, y: 70), CGPoint(x: 108, y: 70))
            case .right: (CGPoint(x: 240 - near, y: 70), CGPoint(x: 132, y: 70))
            case .top: (CGPoint(x: 120, y: near), CGPoint(x: 120, y: 74))
            case .bottom: (CGPoint(x: 120, y: 140 - near), CGPoint(x: 120, y: 66))
            }
            let go = eased(0.18, 0.38), now = mix(from, to, go)
            context.stroke(Path { $0.move(to: from); $0.addLine(to: now) }, with: .color(theme.accent.opacity(0.25)), style: .init(lineWidth: 10, lineCap: .round))
            finger(now, press: eased(0, 0.12))
        }
    }

    // MARK: Lo que pasa en la pantalla

    /// Lo que lleva recorrido el dedo por el borde.
    private var slide: Double { eased(0.16, 0.84) }
    /// Lo que hace un toque, después del segundo.
    private var done: Double { eased(0.4, 0.62) }

    func screen(_ scene: GestureScene) {
        switch scene {
        case .notes(let onLeft): notes(onLeft)
        case .pocket(let onLeft): pocket(onLeft)
        case .trackpad(let zone, .slide(let action)): slid(action, on: zone)
        case .trackpad(_, .tap(let action)): tapped(action)
        case .windows:
            let leave = eased(0.86, 0.97)
            window(24, 18, 130, 88)
            moved(0, opacity: leave).window(70, 24, 146, 98, tint: theme.review)
            moved(0, opacity: eased(0.12, 0.18) * (1 - leave)).switcher(at: Self.tabs.reduce(0) { $0 + eased($1 - 0.02, $1 + 0.05) })
        case .mouse:
            if time < 0.55 { desktops(eased(0.14, 0.4)) } else { spread(eased(0.64, 0.88)) }
        case .middleClick: link()
        case .scroll(_, let follows): page((follows ? 1 : -1) * 78 * eased(0.15, 0.85))
        case .menuBar: menuBar()
        }
    }

    private func slid(_ action: EdgeActions.Slide, on zone: TrackpadZone) {
        switch action {
        case .volume:
            window(24, 14, 192, 76)
            meter("speaker.wave.3.fill", mix(0.2, 0.85, slide))
        case .brightness:
            window(24, 14, 192, 76)
            box(0, 0, 240, 140, 0, .black, opacity: 0.5 * (1 - slide))
            meter("sun.max.fill", mix(0.2, 0.95, slide))
        case .keyboardLight:
            for row in 0..<4 {
                let count = row == 3 ? 5 : 10 - row, wide = row == 3 ? 92.0 : 15
                let widths = (0..<count).map { row == 3 && $0 == 2 ? wide : 15.0 }, total = widths.reduce(0, +) + Double(count - 1) * 5
                var x = 120 - total / 2
                for width in widths {
                    box(x, 27 + Double(row) * 23, width, 18, 5, theme.card)
                    box(x, 27 + Double(row) * 23, width, 18, 5, theme.accent, opacity: mix(0.05, 0.9, slide))
                    x += width + 5
                }
            }
        case .seek: video(playing: true, at: mix(0.12, 0.82, slide))
        case .track: covers(eased(0.34, 0.54))
        case .tabs:
            let at = stepped(3)
            box(24, 16, 192, 108, 9, theme.card)
            for index in 0..<4 { box(32 + Double(index) * 45, 23, 41, 16, 5, Palette.muted, opacity: 0.15) }
            box(32 + at * 45, 23, 41, 16, 5, theme.accent)
            let content = moved(0, clip: path(32, 46, 176, 70, 6))
            for index in 0..<4 {
                let inner = content.moved((Double(index) - at) * 184)
                inner.box(32, 46, 176, 70, 6, [theme.accent, theme.review, Note.Tint.amber.color, Note.Tint.green.color][index], opacity: 0.35)
                inner.lines(44, 60, [90, 130, 70])
            }
        case .windows: switcher(at: stepped(2))
        case .desktop: desktops(eased(0.34, 0.6))
        // Por los lados, como con dos dedos; arriba y abajo, hacia la derecha avanza.
        case .scroll: page(zone.isSide && !EdgeControl.isNatural() ? 78 * slide : -78 * slide)
        case .undo:
            box(36, 14, 168, 112, 9, theme.card)
            for (index, width) in [96.0, 132, 74, 118, 88].enumerated() {
                box(50, 28 + Double(index) * 18, width, 8, 4, index % 2 == 0 ? theme.accent : theme.review, opacity: index < 2 ? 1 : eased(0.16 + Double(index - 2) * 0.23, 0.24 + Double(index - 2) * 0.23))
            }
        case .cursor:
            box(30, 20, 180, 100, 9, theme.card)
            if zone.isSide {
                let line = 3 - (slide * 3).rounded()
                lines(46, 38, [130, 130, 130, 130], step: 20)
                box(180, 33 + line * 20, 3, 15, 1.5, theme.accent)
            } else {
                for index in 0..<8 { box(46 + Double(index) * 19, 60, 13, 20, 4, Palette.muted, opacity: 0.35) }
                box(41.5 + (slide * 8).rounded() * 19, 52, 3, 36, 1.5, theme.accent)
            }
        }
    }

    private func tapped(_ action: EdgeActions.Tap) {
        switch action {
        case .playPause: video(playing: time < 0.42, at: 0.3 + 0.3 * min(time, 0.42))
        case .next: covers(done)
        case .previous: covers(-done)
        case .mute:
            window(24, 14, 192, 76)
            meter(time < 0.42 ? "speaker.wave.3.fill" : "speaker.slash.fill", 0.7 * (1 - done))
        case .lastWindow:
            let away = sin(done * .pi) * 34
            let back = { window(34 - away, 18, 118, 78) }, front = { window(88 + away, 44, 118, 78, tint: theme.accent) }
            if done < 0.5 { front(); back() } else { back(); front() }
        case .missionControl: spread(done)
        case .lockScreen:
            window(40, 20, 160, 100)
            box(0, 0, 240, 140, 0, theme.ground, opacity: 0.94 * done)
            symbol(done < 0.6 ? "lock.open.fill" : "lock.fill", 120, 70, size: 38, theme.accent, opacity: done)
        case .notes:
            window(24, 20, 140, 100)
            for (index, tint) in [Note.Tint.amber, .blue, .green].enumerated() { box(mix(242, 196, eased(0.4 + Double(index) * 0.05, 0.58 + Double(index) * 0.05)), 36 + Double(index) * 25, 60, 20, 6, tint.color) }
        }
    }

    /// Un paso cada vez, repartidos por el recorrido del dedo.
    private func stepped(_ count: Int) -> Double {
        (1...count).reduce(0) { total, index in
            let at = 0.2 + 0.56 * Double(index) / Double(count + 1)
            return total + eased(at, at + 0.09)
        }
    }

    private func meter(_ name: String, _ amount: Double) {
        box(44, 100, 152, 28, 14, theme.card)
        symbol(name, 64, 114, size: 13, Palette.ink)
        box(84, 111, 98, 6, 3, theme.track)
        box(84, 111, 98 * amount, 6, 3, theme.accent, opacity: amount > 0.02 ? 1 : 0)
    }
    private func video(playing: Bool, at place: Double) {
        box(30, 14, 180, 112, 10, theme.card)
        symbol(playing ? "play.fill" : "pause.fill", 120, 62, size: 34, playing ? Palette.ink : theme.accent)
        box(46, 106, 148, 6, 3, theme.track)
        box(46, 106, 148 * place, 6, 3, theme.accent)
        dot(CGPoint(x: 46 + 148 * place, y: 109), 6, theme.accent)
    }
    /// Las carátulas pasan una vez, por mucho que se deslice.
    private func covers(_ move: Double) {
        let colors = [Note.Tint.amber.color, theme.review, theme.accent, Note.Tint.pink.color, Note.Tint.green.color]
        for index in 0..<5 {
            let away = Double(index) - 2 - move, size = mix(74, 48, min(abs(away), 1)), x = 120 + away * 82
            box(x - size / 2, 58 - size / 2, size, size, 10, colors[index], opacity: mix(1, 0.45, min(abs(away), 1)))
            symbol("music.note", x, 58, size: size * 0.38, theme.ground, opacity: 0.8)
        }
        lines(84, 108, [72], Palette.ink, opacity: 0.8)
        lines(96, 119, [48])
    }
    private func desktops(_ move: Double) {
        moved(-240 * move).window(34, 24, 150, 92, tint: theme.accent)
        let next = moved(240 * (1 - move))
        next.window(24, 20, 104, 74, tint: theme.review)
        next.window(108, 46, 108, 74)
    }
    private func spread(_ amount: Double) {
        let places: [(CGPoint, CGPoint, Color?)] = [(CGPoint(x: 34, y: 22), CGPoint(x: 22, y: 14), nil), (CGPoint(x: 92, y: 16), CGPoint(x: 128, y: 14), theme.review),
                                                     (CGPoint(x: 44, y: 50), CGPoint(x: 22, y: 76), Note.Tint.amber.color), (CGPoint(x: 76, y: 38), CGPoint(x: 128, y: 76), theme.accent)]
        for (from, to, tint) in places {
            let place = mix(from, to, amount)
            window(place.x, place.y, mix(112, 90, amount), mix(76, 52, amount), tint: tint)
        }
    }
    private func switcher(at place: Double) {
        box(14, 34, 212, 72, 13, theme.card)
        for (index, color) in [theme.accent, Note.Tint.amber.color, Note.Tint.green.color, theme.review].enumerated() {
            box(24 + Double(index) * 50, 46, 42, 48, 7, color, opacity: mix(1, 0.4, min(abs(Double(index) - place), 1)))
        }
        ring(20.5 + place * 50, 42.5, 49, 55, 10, Palette.ink, line: 2.5)
    }
    /// `offset`: lo que se mueve la página, hacia abajo si es positivo.
    private func page(_ offset: Double) {
        box(44, 12, 152, 116, 9, theme.card)
        let inner = moved(0, offset, clip: path(52, 18, 136, 104, 5))
        // Hay página por arriba y por abajo: puede ir en los dos sentidos.
        for block in -2..<4 {
            let y = 22 + Double(block) * 58
            inner.box(58, y, 124, 30, 6, [theme.accent, theme.review, Note.Tint.amber.color][(block + 3) % 3], opacity: 0.75)
            inner.lines(58, y + 36, [110, 80], step: 10)
        }
        box(190, mix(52, 34, offset / 78), 3, 26, 1.5, Palette.muted, opacity: 0.6)
    }
    private func link() {
        let click = eased(0.52, 0.68)
        box(24, 12, 192, 116, 9, theme.card)
        box(32, 19, 60, 17, 5, Palette.muted, opacity: 0.25)
        box(96, 19, 60 * click, 17, 5, theme.accent, opacity: click)
        lines(38, 52, [120, 150])
        box(38, 82, 84, 7, 3.5, theme.accent)
        box(38, 91, 84, 1.5, 0.7, theme.accent)
        lines(38, 104, [136])
        pointer(mix(CGPoint(x: 178, y: 112), CGPoint(x: 92, y: 84), eased(0.08, 0.38)), press: press(at: 0.5))
    }
    private func menuBar() {
        let near = eased(0.08, 0.36), out = eased(0.48, 0.66)
        box(0, 0, 240, 24, 0, theme.card)
        symbol("apple.logo", 14, 12, size: 11, Palette.ink)
        lines(28, 9.5, [26], Palette.ink, opacity: 0.6)
        // Los escondidos salen entre la flecha y los de siempre.
        let hidden = ["cloud.fill", "bell.fill", "paperplane.fill"], shift = 54 * out
        for (index, name) in hidden.enumerated() { symbol(name, 172 - shift + Double(index + 1) * 18, 12, size: 10, theme.accent, opacity: out) }
        symbol("chevron.left", 172 - shift, 12, size: 11, Palette.ink)
        for (index, name) in ["wifi", "battery.75percent"].enumerated() { symbol(name, 192 + Double(index) * 24, 12, size: 10, Palette.ink) }
        window(40, 44, 160, 82)
        // La flecha se aparta al pulsarla; el puntero se queda donde estaba.
        pointer(mix(CGPoint(x: 96, y: 96), CGPoint(x: 171, y: 12), near), press: press(at: 0.44))
    }

    // MARK: Notas y Bolsillo

    /// Las medidas son para el lado derecho; esto las pasa al izquierdo.
    private func side(_ x: Double, _ width: Double = 0, _ onLeft: Bool) -> Double { onLeft ? 240 - x - width : x }

    private func notes(_ onLeft: Bool) {
        window(side(20, 104, onLeft), 24, 104, 92)
        let near = eased(0.06, 0.32), open = eased(0.58, 0.8)
        for (index, tint) in [Note.Tint.amber, .blue, .green].enumerated() {
            let out = eased(0.26 + Double(index) * 0.03, 0.44 + Double(index) * 0.03) * (1 - open), isPointed = index == 1 && time > 0.3
            box(side(mix(242, isPointed ? 206 : 214, out), 60, onLeft), 38 + Double(index) * 23, 60, 18, 5, tint.color)
        }
        let x = side(mix(242, 132, open), 98, onLeft)
        box(x, 24, 98, 92, 11, Note.Tint.blue.color)
        for (index, width) in [56.0, 40, 50].enumerated() {
            box(x + 11, 40 + Double(index) * 20, 11, 11, 3, .white, opacity: 0.9)
            box(x + 28, 42.5 + Double(index) * 20, width, 6, 3, .white, opacity: 0.75)
        }
        pointer(CGPoint(x: side(mix(96, 222, near), onLeft), y: mix(122, 69, near)), press: press(at: 0.54))
    }

    private func pocket(_ onLeft: Bool) {
        window(side(20, 104, onLeft), 24, 104, 92)
        let carry = eased(0.08, 0.56), out = eased(0.34, 0.52), drop = eased(0.62, 0.7), leave = eased(0.74, 0.92)
        let x = side(mix(242, 146, out), 84, onLeft)
        box(x, 20, 84, 100, 12, theme.card)
        box(x + 11, 31, 30, 5, 2.5, Palette.muted, opacity: 0.5)
        // Mientras lleva algo encima, el bolsillo se marca.
        if drop < 1 { ring(x + 1, 21, 82, 98, 11, theme.accent) }
        let hand = CGPoint(x: mix(62, 196, carry), y: mix(92, 74, carry))
        for index in [1, 0] {
            // Van juntos y, al soltarlos, cada uno a su sitio.
            let stacked = CGPoint(x: side(hand.x, onLeft) - 14 + Double(index) * 5, y: hand.y - 18 - Double(index) * 5), placed = CGPoint(x: x + 12 + Double(index) * 32, y: 52)
            box(mix(stacked.x, placed.x, drop), mix(stacked.y, placed.y, drop), 26, 33, 5, index == 0 ? theme.accent : theme.review)
        }
        pointer(CGPoint(x: side(mix(hand.x, 134, leave), onLeft), y: mix(hand.y, 112, leave)))
    }
    private func side(_ x: Double, _ onLeft: Bool) -> Double { side(x, 0, onLeft) }
}

private extension TrackpadZone {
    var isSide: Bool { self == .edge(.left) || self == .edge(.right) }
}
