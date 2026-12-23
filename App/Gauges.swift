import SwiftUI

/// Anillo dibujado con capas: lo anima el servidor gráfico, así que Brisa no trabaja en cada fotograma.
struct Ring: NSViewRepresentable {
    let value: Double
    let color: Color
    var width: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> RingView { RingView() }
    func updateNSView(_ view: RingView, context: Context) {
        view.update(value: min(max(value, 0), 1), color: NSColor(color), width: width, animated: !reduceMotion)
    }
}

final class RingView: NSView {
    private let track = CAShapeLayer(), arc = CAShapeLayer(), gradient = CAGradientLayer()
    private var color = NSColor.controlAccentColor

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        for shape in [track, arc] {
            shape.fillColor = nil
            shape.lineCap = .round
        }
        arc.strokeColor = .black
        arc.strokeEnd = 0
        gradient.startPoint = CGPoint(x: 0.5, y: 1)
        gradient.endPoint = CGPoint(x: 0.5, y: 0)
        gradient.mask = arc
        layer?.addSublayer(track)
        layer?.addSublayer(gradient)
        setAccessibilityElement(false)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(value: Double, color: NSColor, width: CGFloat, animated: Bool) {
        if color != self.color {
            self.color = color
            applyColors()
        }
        if arc.lineWidth != width {
            arc.lineWidth = width
            track.lineWidth = width
            needsLayout = true
        }
        guard abs(arc.strokeEnd - value) > 0.002 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.6)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        arc.strokeEnd = value
        CATransaction.commit()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let base = color.usingColorSpace(.sRGB) ?? color
            track.strokeColor = base.withAlphaComponent(0.2).cgColor
            gradient.colors = [(base.blended(withFraction: 0.35, of: .white) ?? base).cgColor, base.cgColor]
        }
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let radius = max(0, min(bounds.width, bounds.height) / 2 - arc.lineWidth / 2)
        let path = CGMutablePath()
        // Desde arriba y en el sentido del reloj.
        path.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: radius, startAngle: .pi / 2, endAngle: -1.5 * .pi, clockwise: true)
        for layer in [track, arc, gradient] { layer.frame = bounds }
        track.path = path
        arc.path = path
        CATransaction.commit()
    }
}

/// Curva de los últimos minutos. Cambia una vez por muestra y no se anima.
struct Sparkline: NSViewRepresentable {
    let values: [Double]
    let color: Color

    func makeNSView(context: Context) -> SparklineView { SparklineView() }
    func updateNSView(_ view: SparklineView, context: Context) { view.update(values: values, color: NSColor(color)) }
}

final class SparklineView: NSView {
    private let line = CAShapeLayer(), area = CAShapeLayer(), gradient = CAGradientLayer()
    private var values: [Double] = []
    private var color: NSColor?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        line.fillColor = nil
        line.lineWidth = 2
        line.lineJoin = .round
        line.lineCap = .round
        gradient.startPoint = CGPoint(x: 0.5, y: 1)
        gradient.endPoint = CGPoint(x: 0.5, y: 0)
        gradient.mask = area
        layer?.addSublayer(gradient)
        layer?.addSublayer(line)
        setAccessibilityElement(false)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(values: [Double], color: NSColor) {
        if color != self.color {
            self.color = color
            applyColors()
        }
        guard values != self.values else { return }
        self.values = values
        draw()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            guard let base = color?.usingColorSpace(.sRGB) else { return }
            line.strokeColor = base.cgColor
            gradient.colors = [base.withAlphaComponent(0.45).cgColor, base.withAlphaComponent(0).cgColor]
        }
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }
    override func layout() {
        super.layout()
        draw()
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for layer in [line, area, gradient] { layer.frame = bounds }
        guard values.count > 1, bounds.width > 0 else {
            line.path = nil
            area.path = nil
            return
        }
        // Entra por la derecha, con la escala completa de 0 a 100 %.
        let step = bounds.width / CGFloat(Monitor.historyLength - 1), height = bounds.height - 4
        let points = values.enumerated().map { index, value in
            CGPoint(x: bounds.width - CGFloat(values.count - 1 - index) * step, y: 2 + height * min(max(value, 0), 1))
        }
        let path = CGMutablePath()
        path.addLines(between: points)
        line.path = path
        let fill = CGMutablePath()
        fill.addLines(between: [CGPoint(x: points[0].x, y: 0)] + points + [CGPoint(x: points[points.count - 1].x, y: 0)])
        fill.closeSubpath()
        area.path = fill
    }
}
