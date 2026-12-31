import SwiftUI

/// El gesto de la zona elegida: el trackpad, la pantalla y qué es lo que se ve. Encima del dibujo donde se eligen.
struct TrackpadHowTo: View {
    @Environment(\.theme) private var theme
    let zone: TrackpadZone, effect: GestureScene.Effect
    @State private var clock = SceneClock()

    var body: some View {
        // Tres fichas iguales, de lado a lado como el dibujo de abajo.
        HStack(spacing: 12) {
            ForEach([ScenePicture.Part.device, .screen], id: \.self) { ScenePicture(scene: .trackpad(zone, effect), part: $0, clock: clock).frame(maxWidth: .infinity) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(effect.name).lettering(.section).fixedSize(horizontal: false, vertical: true)
                Text(zone.gesture).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(theme.track, in: .rect(cornerRadius: 12, style: .continuous))
        }
        .fixedSize(horizontal: false, vertical: true).plays(.trackpad(zone, effect), on: clock)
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
