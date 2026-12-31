import SwiftUI

/// Un dedo hace el gesto en su sitio del trackpad y en el centro se ve lo que consigue.
struct TrackpadDemo: View {
    let zone: TrackpadZone, effect: Effect
    let ended: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Effect: Hashable, Sendable {
        case slide(EdgeActions.Slide), tap(EdgeActions.Tap)
        var name: String { switch self { case .slide(let action): action.name; case .tap(let action): action.name } }
        var symbol: String { switch self { case .slide(let action): action.symbol; case .tap(let action): action.symbol } }
    }

    var body: some View {
        Group {
            if reduceMotion { TrackpadStage(progress: 0.6, zone: zone, effect: effect).task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { ended() } } } else {
                Played(seconds: 2.9, ended: ended) { TrackpadStage(progress: $0, zone: zone, effect: effect) }
            }
        }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct TrackpadStage: View, Animatable {
    private static let margin = TrackpadMap.margin
    @Environment(\.theme) private var theme
    var progress: Double
    let zone: TrackpadZone, effect: TrackpadDemo.Effect
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// Lo que lleva recorrido el dedo.
    private var slide: Double { eased(progress, 0.2, 0.78) }
    private var shown: Double { eased(progress, 0.02, 0.12) * (1 - eased(progress, 0.92, 1)) }

    var body: some View {
        GeometryReader { proxy in
            let inner = CGSize(width: proxy.size.width - 2 * Self.margin, height: proxy.size.height - 2 * Self.margin)
            ZStack {
                VStack(spacing: 10) {
                    Image(systemName: effect.symbol).font(.system(size: 26, weight: .semibold)).foregroundStyle(theme.accent).frame(height: 32)
                    Text(effect.name).lettering(.strong).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.center)
                    if case .slide(let action) = effect { Canvas { context, _ in result(action, context) }.frame(width: 150, height: 34) }
                }
                .padding(14)
                // Tapa justo el centro, lo que queda entre los cuatro bordes.
                .frame(width: TrackpadZone.edge(.top).frame(in: inner).width, height: TrackpadZone.edge(.left).frame(in: inner).height)
                .background(theme.card, in: .rect(cornerRadius: 18, style: .continuous))
                .contrastBorder(RoundedRectangle(cornerRadius: 18, style: .continuous))
                // En una esquina, lo que hace sale al segundo toque.
                .scaleEffect(isTap ? mix(0.9, 1, eased(progress, 0.36, 0.46)) : 1).opacity(isTap ? eased(progress, 0.34, 0.42) * shown : shown)
                // El dedo, encima: al entrar hacia el centro no se esconde detrás.
                Canvas { context, size in finger(context, size) }
            }
        }
    }

    private var isTap: Bool { if case .corner = zone { true } else { false } }

    private func finger(_ context: GraphicsContext, _ size: CGSize) {
        let inner = CGSize(width: size.width - 2 * Self.margin, height: size.height - 2 * Self.margin), frame = zone.frame(in: inner).offsetBy(dx: Self.margin, dy: Self.margin)
        let near = 13.0, right = size.width - near, bottom = size.height - near
        let (from, to): (CGPoint, CGPoint) = switch zone {
        case .edge(.left): (CGPoint(x: near, y: frame.maxY), CGPoint(x: near, y: frame.minY))
        case .edge(.right): (CGPoint(x: right, y: frame.maxY), CGPoint(x: right, y: frame.minY))
        case .edge(.top): (CGPoint(x: frame.minX, y: near), CGPoint(x: frame.maxX, y: near))
        case .edge(.bottom): (CGPoint(x: frame.minX, y: bottom), CGPoint(x: frame.maxX, y: bottom))
        case .corner(let corner): {
            let point = CGPoint(x: corner == .topLeft || corner == .bottomLeft ? 26 : size.width - 26, y: corner == .topLeft || corner == .topRight ? 26 : size.height - 26)
            return (point, point)
        }()
        case .flick(.left): (CGPoint(x: near, y: size.height / 2), CGPoint(x: size.width * 0.3, y: size.height / 2))
        case .flick(.right): (CGPoint(x: right, y: size.height / 2), CGPoint(x: size.width * 0.7, y: size.height / 2))
        case .flick(.top): (CGPoint(x: size.width / 2, y: near), CGPoint(x: size.width / 2, y: size.height * 0.3))
        case .flick(.bottom): (CGPoint(x: size.width / 2, y: bottom), CGPoint(x: size.width / 2, y: size.height * 0.7))
        }
        var pressed = 1.0, moved = slide
        switch zone {
        case .edge: context.stroke(Path { $0.move(to: from); $0.addLine(to: to) }, with: .color(theme.accent.opacity(0.35 * shown)), style: .init(lineWidth: 8, lineCap: .round))
        case .corner:
            for start in [0.16, 0.3] {
                let wave = min(max((progress - start) / 0.2, 0), 1)
                if wave > 0, wave < 1 { ring(context, at: from, radius: 14 + 26 * wave, opacity: 1 - wave) }
            }
            // Dos toques: baja, sube, baja y sube.
            pressed = max(1 - abs(progress - 0.18) / 0.06, 1 - abs(progress - 0.32) / 0.06, 0)
        case .flick: moved = eased(progress, 0.2, 0.42)
        }
        let point = CGPoint(x: mix(from.x, to.x, moved), y: mix(from.y, to.y, moved)), lifted = shown * (isTap ? mix(0.35, 1, pressed) * (1 - eased(progress, 0.42, 0.55)) : 1 - eased(progress, 0.84, 0.92))
        dot(context, at: point, radius: isTap ? mix(17, 14, pressed) : 15, opacity: 0.3 * lifted)
        dot(context, at: point, radius: isTap ? mix(11, 9, pressed) : 9.5, opacity: lifted)
    }

    private func circle(_ point: CGPoint, _ radius: Double) -> Path { Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)) }
    private func dot(_ context: GraphicsContext, at point: CGPoint, radius: Double, opacity: Double) { context.fill(circle(point, radius), with: .color(theme.accent.opacity(opacity))) }
    private func ring(_ context: GraphicsContext, at point: CGPoint, radius: Double, opacity: Double) { context.stroke(circle(point, radius), with: .color(theme.accent.opacity(opacity)), lineWidth: 3) }

    /// Lo que cambia mientras el dedo se mueve, en un hueco de 150 × 34.
    private func result(_ action: EdgeActions.Slide, _ context: GraphicsContext) {
        func bar(_ amount: Double) {
            context.box(0, 13, 150, 8, 4, theme.track)
            context.box(0, 13, 150 * amount, 8, 4, theme.accent)
        }
        func tiles(_ count: Int, at: Double) {
            let step = 156 / Double(count)
            for index in 0..<count { context.box(Double(index) * step, 4, step - 6, 26, 5, theme.track) }
            context.box(at * step, 4, step - 6, 26, 5, theme.accent)
        }
        switch action {
        case .volume, .brightness, .keyboardLight: bar(mix(0.25, 0.9, slide))
        case .seek:
            bar(mix(0.15, 0.85, slide))
            context.fill(circle(CGPoint(x: 150 * mix(0.15, 0.85, slide), y: 17), 7), with: .color(theme.accent))
        // Uno por gesto, por mucho que se deslice.
        case .track, .desktop: tiles(3, at: eased(progress, 0.34, 0.5))
        case .tabs, .windows: tiles(4, at: eased(progress, 0.28, 0.36) + eased(progress, 0.45, 0.53) + eased(progress, 0.62, 0.7))
        case .scroll:
            var page = context
            page.clip(to: Path(CGRect(x: 0, y: 0, width: 150, height: 34)))
            for index in 0..<12 { page.box(20, Double(index) * 11 - 86 * slide + 2, index % 4 == 3 ? 60 : 110, 6, 3, index % 4 == 0 ? theme.accent : theme.track) }
        case .undo:
            let done = 2 + Int(slide * 3.99)
            for index in 0..<5 { context.box(Double(index) * 31, 8, 25, 18, 5, index < done ? theme.accent : theme.track) }
        case .cursor:
            if zone == .edge(.left) || zone == .edge(.right) {
                for index in 0..<3 { context.box(20, 2 + Double(index) * 12, 110, 6, 3, theme.track) }
                context.box(132, 2 + (2 - (slide * 2).rounded()) * 12 - 2, 3, 10, 1.5, theme.accent)
            } else {
                for index in 0..<9 { context.box(5 + Double(index) * 16, 11, 11, 12, 3, theme.track) }
                context.box(1.5 + (slide * 9).rounded() * 16, 5, 3, 24, 1.5, theme.accent)
            }
        }
    }
}
