import SwiftUI

/// Iconos propios de Brisa: dos tonos sobre una cuadrícula de 24 puntos, trazo de 2,2 y esquinas redondas.
enum BrisaIcon {
    case home, clean, organize, apps, wind, shield
    case caches, temporary, logs, trash, leftovers
    case hammer, phone, layers
    case tools, coffee, scroll, middleClick, gestures, edges, windows, notes, pocket, clipboard, menuBar, keyboard, settings
    case downloads, desktop, documents

    fileprivate struct Layer {
        let path: Path
        var isSecondary = false
        var stroke: StrokeStyle?
    }

    fileprivate var layers: [Layer] {
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> Path {
            Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous)
        }
        func circle(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
        func lines(_ groups: [[(Double, Double)]], closed: Bool = false) -> Path {
            Path { path in
                for group in groups {
                    path.addLines(group.map { CGPoint(x: $0.0, y: $0.1) })
                    if closed { path.closeSubpath() }
                }
            }
        }
        func soft(_ path: Path) -> Layer { Layer(path: path, isSecondary: true) }
        func solid(_ path: Path) -> Layer { Layer(path: path) }
        func line(_ path: Path, _ width: Double = 2.2, soft: Bool = false, dash: [CGFloat] = []) -> Layer {
            Layer(path: path, isSecondary: soft, stroke: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
        }

        switch self {
        case .home:
            return [soft(rect(5.2, 9.5, 13.6, 11.5, 2.6)), line(lines([[(3, 11), (12, 3.6), (21, 11)]]), 2.6), solid(rect(9.9, 14, 4.2, 7, 1.4))]
        case .clean:
            let bristles = Path { path in
                path.move(to: CGPoint(x: 9, y: 10))
                path.addLine(to: CGPoint(x: 13.8, y: 14))
                path.addQuadCurve(to: CGPoint(x: 10.4, y: 21), control: CGPoint(x: 13.4, y: 18.5))
                path.addLine(to: CGPoint(x: 3.2, y: 21))
                path.addQuadCurve(to: CGPoint(x: 9, y: 10), control: CGPoint(x: 6.8, y: 16.5))
                path.closeSubpath()
            }
            return [line(lines([[(18.6, 3.6), (12.2, 11.2)]]), 2.6), solid(bristles),
                    soft(star(18.6, 15.2, 3.4)), soft(star(6.4, 5.6, 2.6))]
        case .organize:
            var back = rect(3, 4.4, 9, 8, 2.2)
            back.addPath(rect(3, 6.6, 18, 11, 2.4))
            return [soft(back), solid(rect(3, 10.4, 18, 10, 2.6))]
        case .apps:
            return [solid(rect(3.2, 3.2, 7.8, 7.8, 2.4)), solid(rect(13, 13, 7.8, 7.8, 2.4)), solid(rect(3.2, 13, 7.8, 7.8, 2.4)), soft(circle(16.9, 7.1, 3.9))]
        case .wind:
            func gust(_ y: Double, _ x: Double, up: Bool) -> Path {
                Path { path in
                    path.move(to: CGPoint(x: 3, y: y))
                    path.addLine(to: CGPoint(x: x, y: y))
                    path.addArc(center: CGPoint(x: x, y: y + (up ? -2.7 : 2.7)), radius: 2.7, startAngle: .degrees(up ? 90 : -90),
                                endAngle: .degrees(up ? -160 : 160), clockwise: up)
                }
            }
            return [line(gust(9.4, 11.6, up: true), 2.3), line(gust(13, 17.6, up: true), 2.3), line(gust(16.6, 12.6, up: false), 2.3, soft: true)]
        case .shield:
            let shield = Path { path in
                path.move(to: CGPoint(x: 12, y: 2.8))
                path.addLine(to: CGPoint(x: 20, y: 5.8))
                path.addLine(to: CGPoint(x: 20, y: 11.4))
                path.addQuadCurve(to: CGPoint(x: 12, y: 21.4), control: CGPoint(x: 19.6, y: 18.2))
                path.addQuadCurve(to: CGPoint(x: 4, y: 11.4), control: CGPoint(x: 4.4, y: 18.2))
                path.addLine(to: CGPoint(x: 4, y: 5.8))
                path.closeSubpath()
            }
            return [soft(shield), line(lines([[(8.2, 12), (11, 14.8), (16, 9.2)]]), 2.4)]
        case .caches:
            return [solid(rect(3, 4, 18, 5, 1.7)), soft(rect(4.4, 10, 15.2, 10.6, 2.4)), line(lines([[(9.8, 13.6), (14.2, 13.6)]]))]
        case .temporary:
            return [soft(circle(12, 12, 9.2)), line(circle(12, 12, 8.6), 2), line(lines([[(12, 7), (12, 12), (15.4, 14)]]))]
        case .logs:
            return [soft(rect(4.6, 2.8, 14.8, 18.4, 3)), line(lines([[(8.4, 8), (15.6, 8)], [(8.4, 12), (15.6, 12)], [(8.4, 16), (12.4, 16)]]), 2)]
        case .trash:
            let bin = lines([[(6, 9), (18, 9), (16.9, 20.4), (7.1, 20.4)]], closed: true)
            return [soft(bin), line(bin, 1.8), line(lines([[(4.2, 6), (19.8, 6)], [(9.4, 5.8), (9.8, 3.4), (14.2, 3.4), (14.6, 5.8)]]), 2)]
        case .leftovers:
            return [line(rect(4, 4, 16, 16, 4.6), 2.2, dash: [3.4, 3.9]), soft(circle(12, 12, 4))]
        case .hammer:
            return [soft(rect(10.2, 8, 3.8, 13.4, 1.7)), solid(rect(4, 3.4, 13, 6, 1.8)), line(lines([[(17, 5), (20.4, 7.8)]]), 2.4)]
        case .phone:
            return [soft(rect(6.4, 2.6, 11.2, 18.8, 3)), line(rect(6.4, 2.6, 11.2, 18.8, 3), 2), line(lines([[(10.6, 18), (13.4, 18)]]), 1.8)]
        case .layers:
            func sheet(_ y: Double) -> Path { lines([[(12, y - 4.8), (20.6, y), (12, y + 4.8), (3.4, y)]], closed: true) }
            return [soft(sheet(15.8)), solid(sheet(8.4)), line(sheet(8.4), 1.2)]
        case .tools:
            return [line(lines([[(3.6, 8), (20.4, 8)], [(3.6, 16), (20.4, 16)]]), 2.4, soft: true), solid(circle(8.6, 8, 3.3)), solid(circle(15.4, 16, 3.3))]
        case .coffee:
            return [solid(rect(3.6, 9, 12.8, 11.4, 3.6)), line(rect(14.4, 11, 6, 5.8, 2.7), 2), line(lines([[(7.6, 3.2), (7.6, 5.8)], [(12.4, 3.2), (12.4, 5.8)]]), soft: true)]
        case .scroll:
            return [line(lines([[(8, 19.4), (8, 4.8)], [(4, 8.8), (8, 4.8), (12, 8.8)]]), 2.4), line(lines([[(16, 4.6), (16, 19.2)], [(12, 15.2), (16, 19.2), (20, 15.2)]]), 2.4, soft: true)]
        case .middleClick:
            return [soft(rect(5.4, 2.6, 13.2, 18.8, 6.4)), line(rect(5.4, 2.6, 13.2, 18.8, 6.4), 2), solid(rect(10.4, 5.8, 3.2, 6.2, 1.6))]
        case .gestures:
            return [soft(circle(12, 12, 3.4)), line(lines([[(9.2, 5.4), (12, 2.6), (14.8, 5.4)], [(9.2, 18.6), (12, 21.4), (14.8, 18.6)],
                                                           [(5.4, 9.2), (2.6, 12), (5.4, 14.8)], [(18.6, 9.2), (21.4, 12), (18.6, 14.8)]]), 2.3)]
        case .edges:
            return [soft(rect(2.6, 4.4, 18.8, 15.2, 3.4)), line(rect(2.6, 4.4, 18.8, 15.2, 3.4), 2), line(lines([[(6.8, 9), (6.8, 15)], [(17.2, 9), (17.2, 15)]]), 2.6)]
        case .windows:
            return [soft(rect(2.6, 3.4, 13.4, 11, 2.8)), solid(rect(8, 9.6, 13.4, 11, 2.8))]
        case .notes:
            // Hoja con dos marcas en su borde derecho.
            return [soft(rect(3, 3.4, 14, 17.2, 3)), line(lines([[(6.8, 8.6), (12.6, 8.6)], [(6.8, 12.6), (10.6, 12.6)]]), 2),
                    solid(rect(15.4, 6, 6, 4.6, 1.6)), solid(rect(15.4, 13, 6, 4.6, 1.6))]
        case .pocket:
            // Un bolsillo de pantalón, con su costura.
            func pocket(_ inset: Double) -> Path {
                lines([[(3.6 + inset, 4 + inset), (20.4 - inset, 4 + inset), (20.4 - inset, 15.2 - inset * 0.4), (12, 21 - inset * 1.1), (3.6 + inset, 15.2 - inset * 0.4)]], closed: true)
            }
            return [soft(pocket(0)), line(pocket(0), 2), line(lines([[(7.4, 8.4), (16.6, 8.4)]]), 1.8, dash: [2, 3.2])]
        case .clipboard:
            return [soft(rect(4.4, 4.2, 15.2, 17, 3)), line(rect(4.4, 4.2, 15.2, 17, 3), 2), solid(rect(8.2, 2.2, 7.6, 4.6, 1.7)), line(lines([[(8.6, 11.4), (15.4, 11.4)], [(8.6, 15.6), (13, 15.6)]]), 2)]
        case .menuBar:
            // Una pantalla con su barra y la flecha que saca los iconos.
            var icons = circle(14.6, 7.4, 1.25)
            icons.addPath(circle(18, 7.4, 1.25))
            return [soft(rect(2.4, 3.8, 19.2, 16.4, 3.2)), line(rect(2.4, 3.8, 19.2, 16.4, 3.2), 2), solid(icons), line(lines([[(13.4, 11.2), (10.2, 14.2), (13.4, 17.2)]]), 2.2)]
        case .keyboard:
            var keys = circle(7, 10, 1.25)
            for x in [10.4, 13.7, 17] { keys.addPath(circle(x, 10, 1.25)) }
            return [soft(rect(2.4, 5.4, 19.2, 13.2, 3.2)), line(rect(2.4, 5.4, 19.2, 13.2, 3.2), 2), solid(keys), line(lines([[(8.6, 14.4), (15.4, 14.4)]]))]
        case .downloads:
            // Flecha que cae en su bandeja.
            return [line(lines([[(3.6, 14.6), (3.6, 20.2), (20.4, 20.2), (20.4, 14.6)]]), 2.4, soft: true),
                    line(lines([[(12, 3.4), (12, 14.4)], [(7.4, 10), (12, 14.6), (16.6, 10)]]), 2.4)]
        case .desktop:
            // Pantalla con su pie.
            return [soft(rect(2.6, 3.4, 18.8, 13, 3)), line(rect(2.6, 3.4, 18.8, 13, 3), 2), line(lines([[(8, 20.6), (16, 20.6)]]), 2.4)]
        case .documents:
            // Hoja con la esquina doblada y dos renglones.
            let sheet = lines([[(5.2, 3.4), (13.4, 3.4), (18.8, 8.8), (18.8, 20.6), (5.2, 20.6)]], closed: true)
            return [soft(sheet), line(sheet, 2), line(lines([[(9, 12.4), (15, 12.4)], [(9, 16.2), (13, 16.2)]]), 2)]
        case .settings:
            // Ocho dientes: el trazo se reparte por la circunferencia.
            return [line(circle(12, 12, 8.6), 3.6, soft: true, dash: [0.6, 2 * .pi * 8.6 / 8 - 0.6]), line(circle(12, 12, 5.4), 3.2)]
        }
    }
}

/// Destello de cuatro puntas.
private func star(_ x: Double, _ y: Double, _ r: Double) -> Path {
    Path { path in
        let center = CGPoint(x: x, y: y), tips = [CGPoint(x: x, y: y - r), CGPoint(x: x + r, y: y), CGPoint(x: x, y: y + r), CGPoint(x: x - r, y: y)]
        path.move(to: tips[0])
        for tip in [tips[1], tips[2], tips[3], tips[0]] { path.addQuadCurve(to: tip, control: center) }
        path.closeSubpath()
    }
}

struct IconView: View {
    let icon: BrisaIcon
    var size: CGFloat = 20

    var body: some View {
        // Formas y no `Canvas`: en el panel real de la barra, los iconos en `.primary` dibujados con `Canvas` desaparecían.
        let layers = icon.layers, scale = CGAffineTransform(scaleX: size / 24, y: size / 24)
        ZStack {
            ForEach(layers.indices, id: \.self) { index in
                let layer = layers[index], path = layer.path.applying(scale)
                Group {
                    if let stroke = layer.stroke {
                        path.stroke(style: StrokeStyle(lineWidth: stroke.lineWidth * size / 24, lineCap: stroke.lineCap, lineJoin: stroke.lineJoin,
                                                       dash: stroke.dash.map { $0 * size / 24 }))
                    } else { path.fill() }
                }
                .opacity(layer.isSecondary ? 0.45 : 1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
