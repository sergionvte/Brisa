import SwiftUI

/// La racha, el rasgo de Brisa: una línea que avanza, rueda sobre sí misma y se asienta.
/// `turn` solo crece: de par a impar entra por la izquierda y de impar a par sale por la derecha. Así basta un número y se puede interrumpir.
struct Gust: Shape {
    enum Motion { case draws, passes }
    var turn: Double = 1
    var lineWidth: CGFloat = 3
    var radius: CGFloat = 7
    /// Hasta dónde llega, de 0 a 1 del ancho.
    var reach: Double = 1
    /// Con cada unidad más, el rizo se abre y se vuelve a cerrar una vez.
    var wave: Double = 0
    var motion = Motion.draws

    /// `reach` va aparte: una lectura en vivo cambia de golpe, y aquí cortaría la racha a medio dibujar.
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(turn, wave) }
        set { (turn, wave) = (newValue.first, newValue.second) }
    }

    /// Lo que gira el rizo entero.
    private static let sweep = 250.0

    /// Sale deprisa y se posa.
    static func glide(_ x: Double) -> Double { 1 - pow(1 - min(max(x, 0), 1), 3.4) }
    /// Se pasa un poco y vuelve, como algo que rueda y se asienta.
    private static func settle(_ x: Double) -> Double {
        let back = min(max(x, 0), 1) - 1
        return 1 + 2.3 * back * back * back + 1.3 * back * back
    }
    /// Qué parte se ve en cada momento de lo que no tiene rizo.
    static func window(_ turn: Double) -> ClosedRange<Double> {
        let step = turn.truncatingRemainder(dividingBy: 2)
        return step <= 1 ? 0...glide(step) : glide(step - 1)...1
    }

    func path(in rect: CGRect) -> Path {
        let half = lineWidth / 2, y = rect.maxY - half, start = rect.minX + half
        // Con poco recorrido el rizo es más pequeño: entero se saldría por la izquierda.
        let radius = min(radius, max(0, rect.width * reach - lineWidth) / 1.95), end = max(start, rect.minX + rect.width * reach - radius - half)
        let ripple = 1 - wave.truncatingRemainder(dividingBy: 1), full = Self.sweep * (1 - 0.6 * sin(.pi * ripple * ripple))
        var tail = 0.0, head = end, curl = full
        switch motion {
        case .draws:
            let step = turn.truncatingRemainder(dividingBy: 2)
            guard step > 0 else { return Path() }
            if step < 1 {
                // El rizo empieza a formarse antes de que la línea llegue: rueda mientras avanza.
                head = start + (end - start) * Self.glide(step / 0.75)
                curl = max(0, full * Self.settle((step - 0.1) / 0.9))
            } else { tail = (step - 1) * (step - 1) * (3 - 2 * (step - 1)) }
        // Cruza una vez y se va: en reposo no se ve nada.
        case .passes:
            let step = turn.truncatingRemainder(dividingBy: 1) * 1.6
            guard step > 0 else { return Path() }
            return line(from: start, to: end, y: y, radius: radius, curl: full).trimmedPath(from: max(0, step - 0.6), to: min(1, step)).strokedPath(style)
        }
        guard tail < 1 else { return Path() }
        let whole = line(from: start, to: head, y: y, radius: radius, curl: curl)
        return (tail > 0 ? whole.trimmedPath(from: tail, to: 1) : whole).strokedPath(style)
    }

    private var style: StrokeStyle { .init(lineWidth: lineWidth, lineCap: .round, lineJoin: .round) }

    private func line(from start: CGFloat, to end: CGFloat, y: CGFloat, radius: CGFloat, curl: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: start, y: y))
        path.addLine(to: CGPoint(x: end, y: y))
        if curl > 0.5 && radius > 0 { path.addArc(center: CGPoint(x: end, y: y - radius), radius: radius, startAngle: .degrees(90), endAngle: .degrees(90 - curl), clockwise: true) }
        return path
    }
}

/// El color entra por la izquierda y sale por la derecha: una franja que recorta una forma quieta. Recalcular la forma en cada fotograma costaba mucho más.
struct GustBand: Shape {
    var turn: Double
    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let visible = Gust.window(turn)
        return Path(CGRect(x: rect.minX + rect.width * visible.lowerBound, y: rect.minY, width: rect.width * (visible.upperBound - visible.lowerBound), height: rect.height))
    }
}

/// El icono se inclina con la racha y vuelve.
private struct Lean: GeometryEffect {
    var turn: Double
    let isOn: Bool
    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let step = turn.truncatingRemainder(dividingBy: 1), sway = sin(.pi * 1.5 * step) * (1 - step) * (isOn ? 1 : 0.55)
        let center = CGAffineTransform(translationX: size.width / 2 + sway * 7, y: size.height / 2)
        return .init(center.rotated(by: sway * 13 * .pi / 180).translatedBy(x: -size.width / 2, y: -size.height / 2))
    }
}

extension Animation {
    /// El tiempo corre igual: cada parte de la racha lleva dentro su propio ritmo.
    static func gust(_ duration: Double) -> Animation { .linear(duration: duration) }
}

/// Abre el rizo y lo vuelve a cerrar. Si ya se está moviendo, sigue desde donde esté.
@MainActor func ripple(_ wave: Binding<Double>, reduceMotion: Bool) {
    if !reduceMotion { withAnimation(.gust(0.7)) { wave.wrappedValue += 1 } }
}

extension EnvironmentValues {
    /// El control propio que se está pulsando.
    @Entry fileprivate var isHeld = false
}

/// Lleva `turn` a encendido o apagado; sin duración, de golpe.
@MainActor private func flip(_ turn: Binding<Double>, to isOn: Bool, animation: Animation?) {
    guard (Int(turn.wrappedValue) % 2 == 1) != isOn else { return }
    withAnimation(animation) { turn.wrappedValue += 1 }
}

// MARK: Interruptor y casilla

extension ToggleStyle where Self == GustSwitch { static var gust: GustSwitch { GustSwitch() } }
extension ToggleStyle where Self == GustCheckbox { static var gustCheckbox: GustCheckbox { GustCheckbox() } }

struct GustSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                VisibleLabel { configuration.label }
                Knob(isOn: configuration.isOn)
            }
        }
        .buttonStyle(ControlPress())
        // Para VoiceOver es el interruptor de macOS.
        .accessibilityRepresentation { Toggle(configuration).toggleStyle(.switch) }
    }

    private struct Knob: View {
        @Environment(\.theme) private var theme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isHeld) private var isHeld
        let isOn: Bool
        @State private var turn: Double

        init(isOn: Bool) {
            self.isOn = isOn
            _turn = State(initialValue: isOn ? 1 : 0)
        }

        var body: some View {
            ZStack {
                Capsule(style: .circular).strokeBorder(isOn ? theme.accent : Palette.muted, lineWidth: 2)
                // Al pulsar se estira hacia donde va a ir. Encendido queda debajo del color, que lo tapa y lo destapa al pasar.
                Capsule(style: .circular).fill(Palette.muted).frame(width: isHeld ? 17 : 12, height: 12).padding(.leading, 6).frame(maxWidth: .infinity, alignment: .leading)
                Capsule(style: .circular).fill(theme.accent).clipShape(GustBand(turn: turn))
                Gust(turn: turn, radius: 7).fill(theme.onAccent).padding(.leading, 6.5).padding(.trailing, 3.5).padding(.bottom, 3.5)
            }
            .frame(width: 44, height: 24).compositingGroup()
            .scaleEffect(isHeld && !reduceMotion ? 0.95 : 1).animation(reduceMotion ? nil : .snappy(duration: 0.25), value: isHeld)
            .onChange(of: isOn) { flip($turn, to: isOn, animation: reduceMotion ? nil : .gust(isOn ? 0.55 : 0.34)) }
        }
    }
}

struct GustCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Box(isOn: configuration.isOn, isMixed: configuration.isMixed).alignmentGuide(.firstTextBaseline) { _ in 13.5 }
                VisibleLabel { configuration.label.multilineTextAlignment(.leading) }
            }
        }
        .buttonStyle(ControlPress())
        .accessibilityRepresentation { Toggle(configuration).toggleStyle(.checkbox) }
    }

    private struct Box: View {
        @Environment(\.theme) private var theme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isHeld) private var isHeld
        let isOn: Bool, isMixed: Bool
        @State private var turn: Double

        init(isOn: Bool, isMixed: Bool) {
            (self.isOn, self.isMixed) = (isOn, isMixed)
            _turn = State(initialValue: isOn && !isMixed ? 1 : 0)
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 5.5, style: .continuous), isFilled = isOn || isMixed
            shape.fill(isFilled ? theme.accent : .clear).overlay { if !isFilled { shape.strokeBorder(Palette.muted, lineWidth: 1.7) } }
                .overlay {
                    if isMixed { Capsule().fill(theme.onAccent).frame(width: 9, height: 2.2) } else {
                        CheckMark().trim(from: 0, to: Gust.window(turn).upperBound).stroke(theme.onAccent, style: .init(lineWidth: 2.2, lineCap: .round, lineJoin: .round)).opacity(isFilled ? 1 : 0)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isFilled)
                .frame(width: 18, height: 18)
                .scaleEffect(isHeld && !reduceMotion ? 0.86 : 1).animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.35), value: isHeld)
                // Solo se traza al marcar: desmarcar es quitarla sin más.
                .onChange(of: isOn && !isMixed) { _, isChecked in flip($turn, to: isChecked, animation: isChecked && !reduceMotion ? .gust(0.26) : nil) }
        }
    }

    private struct CheckMark: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addLines([CGPoint(x: 4.9, y: 9.3), CGPoint(x: 7.9, y: 12.3), CGPoint(x: 13.2, y: 6.2)])
            return path
        }
    }
}

/// `labelsHidden` no llega solo a un estilo propio.
private struct VisibleLabel<Label: View>: View {
    @Environment(\.labelsVisibility) private var visibility
    @ViewBuilder let label: Label
    var body: some View { if visibility != .hidden { label } }
}

private struct ControlPress: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.isHeld, configuration.isPressed).opacity(isEnabled ? 1 : 0.4).contentShape(.rect).contentShape(.focusEffect, .rect(cornerRadius: 8))
    }
}

// MARK: Icono, medida, final y salida

/// Icono de algo que se enciende: el color lo cruza y, en el panel, además lo rodea una racha. Ahí, apagado es solo un contorno.
struct Glyph: View {
    enum Fill { case neutral, on, caution }
    @Environment(\.theme) private var theme
    @Environment(\.isOnCard) private var isOnCard
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let icon: BrisaIcon
    let size: CGFloat
    let fill: Fill
    let isWindy: Bool
    @State private var turn: Double
    @State private var sway = 0.0
    @State private var passes = 0.0

    init(icon: BrisaIcon, size: CGFloat = 32, fill: Fill = .neutral, isWindy: Bool = false) {
        (self.icon, self.size, self.fill, self.isWindy) = (icon, size, fill, isWindy)
        _turn = State(initialValue: fill == .on ? 1 : 0)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous), isOn = fill == .on
        IconView(icon: icon, size: size * 0.54).foregroundStyle(isOn ? theme.onAccent : fill == .caution ? Palette.cautionIcon : isWindy ? Palette.muted : Palette.ink)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isOn)
            .modifier(Lean(turn: sway, isOn: isOn))
            .frame(width: size, height: size)
            .background { shape.fill(theme.accent).clipShape(GustBand(turn: turn)) }
            .background { if isWindy && fill == .neutral { shape.strokeBorder(Palette.muted, lineWidth: 1.5) } }
            .background(fill == .caution ? Palette.cautionFill : isOnCard ? theme.chip : isWindy ? .clear : theme.card, in: shape)
            .overlay(alignment: .topLeading) {
                if isWindy {
                    Gust(turn: passes, radius: 8, motion: .passes).fill(theme.accent)
                        .frame(width: size + 24, height: size + 14).offset(x: -12, y: -11).allowsHitTesting(false)
                }
            }
            .accessibilityHidden(true)
            .onChange(of: isOn) {
                flip($turn, to: isOn, animation: reduceMotion ? nil : .gust(isOn ? 0.36 : 0.26))
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: isOn ? 0.46 : 0.3)) { sway += 1 }
                if isOn && isWindy { withAnimation(.timingCurve(0.3, 0.2, 0.4, 1, duration: 0.52)) { passes += 1 } }
            }
    }
}

/// Una medida importante: la racha llega hasta donde llega lo ocupado. Se dibuja una vez al entrar en la pantalla, y el rizo responde al puntero.
struct GustMeter: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isOnCard) private var isOnCard
    let value: Double
    var lineWidth: CGFloat = 8
    var radius: CGFloat = 11
    /// Solo si responde a lo que se acaba de marcar: las lecturas en vivo cambian sin moverse.
    var isAnimated = false
    @State private var turn = 0.0
    @State private var wave = 0.0

    var body: some View {
        ZStack(alignment: .bottom) {
            Capsule().fill(isOnCard ? theme.chip : theme.ground).frame(height: lineWidth).contrastBorder(Capsule())
            Line(reach: value, turn: turn, wave: wave, lineWidth: lineWidth, radius: radius, color: theme.accent)
                .animation(reduceMotion || !isAnimated ? nil : .spring(duration: 0.55, bounce: 0.18), value: value)
        }
        .frame(height: radius * 2 + lineWidth).contentShape(.rect)
        .onAppear { flip($turn, to: true, animation: reduceMotion ? nil : .gust(0.9)) }
        .onChange(of: value) { if isAnimated { ripple($wave, reduceMotion: reduceMotion) } }
        .onHover { if $0 { ripple($wave, reduceMotion: reduceMotion) } }
    }

    /// El largo se anima aparte del dibujo: así ninguno corta al otro.
    private struct Line: View, Animatable {
        var reach: Double
        let turn: Double, wave: Double, lineWidth: CGFloat, radius: CGFloat, color: Color
        nonisolated var animatableData: Double {
            get { reach }
            set { reach = newValue }
        }
        var body: some View { Gust(turn: turn, lineWidth: lineWidth, radius: radius, reach: reach, wave: wave).fill(color) }
    }
}

/// La racha que recorre un botón con el puntero encima y que se va con él. Va por el borde y no por dentro: así la esquina
/// del propio botón es la que hace el rizo y nunca toca el texto. `radius` es el del botón.
struct HoverGust: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isHovering: Bool
    let color: Color
    let radius: CGFloat
    /// En un botón relleno, pegada al borde parecería una sombra: va un poco hacia dentro.
    var isInset = false
    @State private var turn = 0.0
    var body: some View {
        let inset: CGFloat = isInset ? 3 : 0, radius = radius - inset
        // La mitad de fuera se recorta con la forma del botón.
        EdgeGust(turn: turn, radius: radius).stroke(color, style: .init(lineWidth: 4, lineCap: .round))
            .clipShape(.rect(cornerRadius: radius, style: .continuous)).padding(inset)
            .onChange(of: isHovering) { flip($turn, to: isHovering && !reduceMotion, animation: reduceMotion ? nil : .gust(isHovering ? 0.6 : 0.4)) }
    }
}

/// Entra por abajo a la izquierda, dobla las dos esquinas de la derecha y acaba arriba. `turn`, como en `Gust`.
private struct EdgeGust: Shape {
    var turn: Double
    let radius: CGFloat
    var animatableData: Double { get { turn } set { turn = newValue } }

    func path(in rect: CGRect) -> Path {
        let phase = turn.truncatingRemainder(dividingBy: 2), r = min(radius, rect.height / 2)
        guard phase > 0 else { return Path() }
        func ease(_ t: Double) -> Double { 1 - pow(1 - t, 3) }
        let line = Path { path in
            path.move(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.midY), radius: r)
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.midX, y: rect.minY), radius: r)
            path.addLine(to: CGPoint(x: max(rect.maxX - r * 1.8, rect.midX), y: rect.minY))
        }
        return phase <= 1 ? line.trimmedPath(from: 0, to: ease(phase)) : line.trimmedPath(from: ease(phase - 1), to: 1)
    }
}

/// Se mece una vez cada vez que `isActive` pasa a cierto.
private struct Sway: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    @State private var sway = 0.0
    func body(content: Content) -> some View {
        content.modifier(Lean(turn: sway, isOn: false))
            .onChange(of: isActive) { if isActive && !reduceMotion { withAnimation(.linear(duration: 0.46)) { sway += 1 } } }
    }
}
extension View { func sways(_ isActive: Bool) -> some View { modifier(Sway(isActive: isActive)) } }

/// La ráfaga con la que termina algo. Se dibuja solo si termina a la vista; al volver a la pantalla ya está dibujada.
struct FinishGust: View {
    @Environment(\.theme) private var theme
    @Environment(\.isOnCard) private var isOnCard
    let turn: Double
    /// Algo se quedó sin hacer: la racha no llega al final de su línea.
    var isPartial = false
    var body: some View {
        ZStack(alignment: .bottom) {
            if isPartial { Capsule().fill(isOnCard ? theme.chip : theme.card).frame(height: 9) }
            Gust(turn: turn, lineWidth: 9, radius: 20, reach: isPartial ? 0.74 : 1).fill(theme.accent)
        }
        .frame(width: 170, height: 49).accessibilityHidden(true)
    }

    static func advance(_ turn: Binding<Double>, isDone: Bool, reduceMotion: Bool) {
        flip(turn, to: isDone, animation: isDone && !reduceMotion ? .gust(0.95) : nil)
    }
}

/// Lo que se quita se va con el viento, que al final lo levanta un poco.
struct Wind: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        // En grupo: si no, macOS coloca la casilla por su cuenta y salta antes que su fila.
        content.compositingGroup().modifier(Blow(distance: phase == .didDisappear ? 70 : 0)).opacity(phase == .didDisappear ? 0 : 1)
    }
    private struct Blow: GeometryEffect {
        var distance: Double
        var animatableData: Double {
            get { distance }
            set { distance = newValue }
        }
        func effectValue(size: CGSize) -> ProjectionTransform {
            let lift = distance * distance / 4900
            return .init(CGAffineTransform(translationX: distance, y: -9 * lift).rotated(by: -0.025 * lift))
        }
    }
    /// De arriba abajo, una detrás de otra. Solo lo que se ha pedido quitar, y nunca con «Reducir movimiento»: esta animación no depende de la del cambio.
    @MainActor static func leaving(_ index: Int, isAsked: Bool = true) -> AnyTransition {
        guard isAsked, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return .identity }
        return AnyTransition(Wind().animation(.timingCurve(0.5, 0, 0.8, 0.4, duration: 0.23).delay(Double(index) * 0.055)))
    }
    /// El hueco se cierra cuando ya se han ido.
    @MainActor static var gap: Animation? { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .smooth(duration: 0.2).delay(0.36) }
}
