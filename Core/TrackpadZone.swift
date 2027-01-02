import CoreGraphics

/// Cada sitio del dibujo del trackpad que se puede cambiar, y dónde va.
enum TrackpadZone: Hashable, Sendable {
    case edge(EdgeSlide.Edge), corner(CornerTap.Corner)
    /// Al entrar desde ese borde hacia el centro.
    case flick(EdgeSlide.Edge)

    enum Direction: CaseIterable { case up, down, left, right }

    /// En el orden en que las lee VoiceOver. Hacia dentro vale igual en todas las apps: con una elegida no sale.
    static func all(inApp: Bool) -> [TrackpadZone] {
        EdgeSlide.Edge.allCases.map(Self.edge) + CornerTap.Corner.allCases.map(Self.corner) + (inApp ? [] : EdgeSlide.Edge.allCases.map(Self.flick))
    }

    static let gap = 6.0
    /// Alto del título del centro.
    static let caption = 24.0
    /// Alto de los nombres de arriba y de abajo.
    private static let line = 30.0

    /// El trackpad, en el centro. Los nombres van fuera, cada uno junto a su sitio.
    static func pad(in size: CGSize) -> CGRect {
        CGRect(origin: .zero, size: size).insetBy(dx: min(150, size.width * 0.24) + 8, dy: line + gap)
    }

    /// Lo que responde al puntero: el nombre y su marca, juntos. En un dibujo de ese tamaño, con el origen arriba a la izquierda.
    func frame(in size: CGSize) -> CGRect {
        let pad = Self.pad(in: size), gap = Self.gap, edge = 16.0, corner = 24.0
        let wide = pad.minX + corner, tall = pad.minY + corner
        switch self {
        case .edge(.left), .edge(.right):
            let width = pad.minX + edge
            return CGRect(x: self == .edge(.left) ? 0 : size.width - width, y: tall + gap, width: width, height: size.height - 2 * (tall + gap))
        case .edge(.top), .edge(.bottom):
            let height = pad.minY + edge
            return CGRect(x: wide + gap, y: self == .edge(.top) ? 0 : size.height - height, width: size.width - 2 * (wide + gap), height: height)
        case .corner(let place):
            let isLeft = place == .topLeft || place == .bottomLeft, isTop = place == .topLeft || place == .topRight
            return CGRect(x: isLeft ? 0 : size.width - wide, y: isTop ? 0 : size.height - tall, width: wide, height: tall)
        case .flick(let side):
            let inner = pad.insetBy(dx: edge + gap, dy: edge + gap), half = (inner.width - gap) / 2, middle = 46.0, short = inner.width * 0.62
            let height = (inner.height - middle) / 2 - Self.caption - gap
            switch side {
            case .top: return CGRect(x: inner.midX - short / 2, y: inner.minY, width: short, height: height)
            case .bottom: return CGRect(x: inner.midX - short / 2, y: inner.maxY - height, width: short, height: height)
            case .left, .right: return CGRect(x: side == .left ? inner.minX : inner.maxX - half, y: inner.midY - middle / 2, width: half, height: middle)
            }
        }
    }

    /// Dónde va el nombre.
    func label(in size: CGSize) -> CGRect {
        let frame = frame(in: size), pad = Self.pad(in: size), width = pad.minX - 8
        switch self {
        case .edge(.left), .edge(.right): return CGRect(x: self == .edge(.left) ? 0 : size.width - width, y: frame.midY - 22, width: width, height: 44)
        case .edge(.top): return CGRect(x: frame.minX, y: 0, width: frame.width, height: Self.line)
        case .edge(.bottom): return CGRect(x: frame.minX, y: size.height - Self.line, width: frame.width, height: Self.line)
        case .corner(let place):
            let isLeft = place == .topLeft || place == .bottomLeft, isTop = place == .topLeft || place == .topRight
            return CGRect(x: isLeft ? 0 : size.width - width, y: isTop ? frame.maxY - 44 : frame.minY, width: width, height: 44)
        case .flick: return frame
        }
    }

    /// La marca sobre el trackpad: una franja en los bordes y un punto en las esquinas.
    func mark(in size: CGSize) -> CGRect? {
        let frame = frame(in: size), pad = Self.pad(in: size), inset = 7.0, strip = 7.0, dot = 14.0
        switch self {
        case .edge(.left): return CGRect(x: pad.minX + inset, y: frame.minY, width: strip, height: frame.height)
        case .edge(.right): return CGRect(x: pad.maxX - inset - strip, y: frame.minY, width: strip, height: frame.height)
        case .edge(.top): return CGRect(x: frame.minX, y: pad.minY + inset, width: frame.width, height: strip)
        case .edge(.bottom): return CGRect(x: frame.minX, y: pad.maxY - inset - strip, width: frame.width, height: strip)
        case .corner(let place):
            let isLeft = place == .topLeft || place == .bottomLeft, isTop = place == .topLeft || place == .topRight
            return CGRect(x: isLeft ? pad.minX + 9 : pad.maxX - 9 - dot, y: isTop ? pad.minY + 9 : pad.maxY - 9 - dot, width: dot, height: dot)
        case .flick: return nil
        }
    }

    /// A cuál se pasa con una flecha: la más cercana de las que tiene enfrente y, si no hay, la más cercana hacia ese lado.
    func next(_ direction: Direction, in size: CGSize, inApp: Bool) -> TrackpadZone {
        let here = frame(in: size)
        func cost(_ zone: TrackpadZone) -> Double? {
            let there = zone.frame(in: size)
            let (ahead, aside, drift): (Double, Double, Double) = switch direction {
            case .up: (here.minY - there.maxY, max(there.minX - here.maxX, here.minX - there.maxX), abs(there.midX - here.midX))
            case .down: (there.minY - here.maxY, max(there.minX - here.maxX, here.minX - there.maxX), abs(there.midX - here.midX))
            case .left: (here.minX - there.maxX, max(there.minY - here.maxY, here.minY - there.maxY), abs(there.midY - here.midY))
            case .right: (there.minX - here.maxX, max(there.minY - here.maxY, here.minY - there.maxY), abs(there.midY - here.midY))
            }
            return ahead < 0 ? nil : (aside > 0 ? 10_000 + aside : 0) + ahead + drift * 0.01
        }
        return Self.all(inApp: inApp).filter { $0 != self }.compactMap { zone in cost(zone).map { (zone, $0) } }.min { $0.1 < $1.1 }?.0 ?? self
    }
}
