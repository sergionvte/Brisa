import SwiftUI

/// El gesto de la zona elegida: el trackpad, la pantalla y qué es lo que se ve. Encima del dibujo donde se eligen.
struct TrackpadHowTo: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let zone: TrackpadZone, effect: GestureScene.Effect, run: Int
    let replay: () -> Void

    var body: some View {
        // Tres fichas iguales, de lado a lado como el dibujo de abajo.
        HStack(spacing: 12) {
            ForEach([ScenePicture.Part.device, .screen], id: \.self) { ScenePicture(scene: .trackpad(zone, effect), part: $0, run: run).frame(maxWidth: .infinity) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    Text(effect.name).lettering(.section).fixedSize(horizontal: false, vertical: true).frame(minHeight: 28)
                    Spacer(minLength: 0)
                    if !reduceMotion { Button("Ver otra vez", systemImage: "arrow.clockwise", action: replay).buttonStyle(IconStyle()).help("Ver otra vez").accessibilityHidden(true) }
                }
                Text(zone.gesture).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.leading, 16).padding([.trailing, .vertical], 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(theme.track, in: .rect(cornerRadius: 12, style: .continuous))
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension TrackpadZone {
    var gesture: String {
        switch self {
        case .edge(.left): String(localized: "Desliza un dedo por el borde izquierdo.")
        case .edge(.right): String(localized: "Desliza un dedo por el borde derecho.")
        case .edge(.top): String(localized: "Desliza un dedo por el borde de arriba.")
        case .edge(.bottom): String(localized: "Desliza un dedo por el borde de abajo.")
        case .corner(.topLeft): String(localized: "Toca dos veces la esquina de arriba a la izquierda.")
        case .corner(.topRight): String(localized: "Toca dos veces la esquina de arriba a la derecha.")
        case .corner(.bottomLeft): String(localized: "Toca dos veces la esquina de abajo a la izquierda.")
        case .corner(.bottomRight): String(localized: "Toca dos veces la esquina de abajo a la derecha.")
        case .flick(.left): String(localized: "Entra rápido desde el borde izquierdo hacia el centro.")
        case .flick(.right): String(localized: "Entra rápido desde el borde derecho hacia el centro.")
        case .flick(.top): String(localized: "Entra rápido desde el borde de arriba hacia el centro.")
        case .flick(.bottom): String(localized: "Entra rápido desde el borde de abajo hacia el centro.")
        }
    }
}
