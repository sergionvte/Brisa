import SwiftUI

/// El trackpad, la pantalla y qué es lo que se ve. Encima del dibujo donde se eligen los bordes, que se queda libre.
struct TrackpadHowTo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let zone: TrackpadZone, effect: GestureScene.Effect, run: Int, hasMore: Bool
    let next: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ForEach([ScenePicture.Part.device, .screen], id: \.self) { ScenePicture(scene: .trackpad(zone, effect), part: $0, run: run).frame(maxWidth: 220) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(effect.name).lettering(.section)
                Text(zone.gesture).foregroundStyle(Palette.muted)
                Spacer(minLength: 6)
                // Con «Reducir movimiento» no hay nada que repetir, pero sí otros gestos que ver.
                if hasMore || !reduceMotion { Button(hasMore ? String(localized: "Ver el siguiente") : String(localized: "Ver otra vez"), action: next).buttonStyle(.pill) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(minWidth: 130, maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: 640)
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
