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
    private static let row = 72.0

    /// Su sitio en un dibujo de ese tamaño, con el origen arriba a la izquierda.
    func frame(in size: CGSize) -> CGRect {
        let gap = Self.gap, row = Self.row, side = min(150, (size.width - 2 * gap) * 0.27)
        let center = CGRect(x: side + gap, y: row + gap, width: size.width - 2 * (side + gap), height: size.height - 2 * (row + gap))
        let right = size.width - side, bottom = size.height - row
        switch self {
        case .edge(.left): return CGRect(x: 0, y: center.minY, width: side, height: center.height)
        case .edge(.right): return CGRect(x: right, y: center.minY, width: side, height: center.height)
        case .edge(.top): return CGRect(x: center.minX, y: 0, width: center.width, height: row)
        case .edge(.bottom): return CGRect(x: center.minX, y: bottom, width: center.width, height: row)
        case .corner(.topLeft): return CGRect(x: 0, y: 0, width: side, height: row)
        case .corner(.topRight): return CGRect(x: right, y: 0, width: side, height: row)
        case .corner(.bottomLeft): return CGRect(x: 0, y: bottom, width: side, height: row)
        case .corner(.bottomRight): return CGRect(x: right, y: bottom, width: side, height: row)
        case .flick(let edge):
            let width = (center.width - gap) / 2, height = (center.height - Self.caption - gap) / 2
            let (column, line): (Double, Double) = switch edge { case .top: (0, 0); case .bottom: (1, 0); case .left: (0, 1); case .right: (1, 1) }
            return CGRect(x: center.minX + column * (width + gap), y: center.minY + Self.caption + line * (height + gap), width: width, height: height)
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
