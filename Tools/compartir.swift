// La imagen que enseñan las redes al compartir la página, una por idioma:  swift Tools/compartir.swift   (desde la raíz)
import SwiftUI

let ground = Color(red: 0xCD / 255, green: 0xE8 / 255, blue: 0xE3 / 255), ink = Color(red: 0x0A / 255, green: 0x25 / 255, blue: 0x29 / 255)
let teal = Color(red: 0, green: 0x6E / 255, blue: 0x62 / 255), violet = Color(red: 0x5B / 255, green: 0x45 / 255, blue: 0xC9 / 255)

/// La racha del icono: entra por la izquierda y se riza.
struct Gust: Shape {
    let end: CGFloat, y: CGFloat, radius: CGFloat, up: Bool
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -40, y: y))
            path.addLine(to: CGPoint(x: end, y: y))
            path.addArc(center: CGPoint(x: end, y: y + (up ? -radius : radius)), radius: radius, startAngle: .degrees(up ? 90 : -90), endAngle: .degrees(up ? -160 : 160), clockwise: up)
        }
    }
}

struct Card: View {
    let title: String, line: String, window: String
    func picture(_ name: String) -> Image { Image(nsImage: NSImage(contentsOfFile: "docs/imagenes/\(name)")!).resizable() }
    var body: some View {
        ZStack(alignment: .topLeading) {
            ground
            Gust(end: 470, y: 528, radius: 44, up: true).stroke(teal, style: .init(lineWidth: 24, lineCap: .round))
            Gust(end: 300, y: 566, radius: 22, up: false).stroke(violet, style: .init(lineWidth: 15, lineCap: .round))
            picture(window).interpolation(.high).frame(width: 850, height: 612).shadow(color: ink.opacity(0.35), radius: 30, y: 14).offset(x: 600, y: 72)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    picture("icono.png").frame(width: 72, height: 72)
                    Text("Brisa").font(.system(size: 40, weight: .bold, design: .rounded))
                }
                .padding(.leading, -8)
                Text(title).font(.system(size: 64, weight: .bold, design: .rounded)).tracking(-1.4).lineSpacing(-4).padding(.top, 20)
                Text(line).font(.system(size: 27, weight: .medium)).lineSpacing(3).padding(.top, 18)
            }
            .foregroundStyle(ink).frame(width: 510, alignment: .leading).padding(.leading, 60).padding(.top, 48)
        }
        .frame(width: 1200, height: 630).clipped()
    }
}

@MainActor func save(_ card: Card, _ name: String) {
    let image = ImageRenderer(content: card).cgImage!
    try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(filePath: "docs/imagenes/\(name)"))
}
MainActor.assumeIsolated {
    save(Card(title: "Lo que le\nfaltaba a tu Mac", line: "Utilidades, limpieza y orden,\nconsumiendo muy pocos recursos.", window: "inicio.png"), "compartir-es.png")
    save(Card(title: "What your Mac\nwas missing", line: "Utilities, cleanup and tidy folders,\ndesigned to use very few resources.", window: "home.png"), "compartir-en.png")
}
