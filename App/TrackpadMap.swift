import SwiftUI

extension EdgeSlide.Edge {
    var name: String {
        switch self {
        case .left: String(localized: "Izquierdo")
        case .right: String(localized: "Derecho")
        case .top: String(localized: "De arriba")
        case .bottom: String(localized: "De abajo")
        }
    }
}
extension CornerTap.Corner {
    var name: String {
        switch self {
        case .topLeft: String(localized: "Arriba izquierda")
        case .topRight: String(localized: "Arriba derecha")
        case .bottomLeft: String(localized: "Abajo izquierda")
        case .bottomRight: String(localized: "Abajo derecha")
        }
    }
}

/// Lo que se puede elegir en un menú de borde o de esquina.
protocol TrackpadAction: Hashable, CaseIterable {
    var name: String { get }
    var symbol: String { get }
}
extension EdgeActions.Slide: TrackpadAction {
    var name: String {
        switch self {
        case .volume: String(localized: "Volumen")
        case .brightness: String(localized: "Brillo")
        case .seek: String(localized: "Adelantar o retroceder")
        case .track: String(localized: "Cambiar de canción")
        case .desktop: String(localized: "Cambiar de escritorio")
        case .windows: String(localized: "Cambiar de ventana")
        case .keyboardLight: String(localized: "Luz del teclado")
        case .tabs: String(localized: "Cambiar de pestaña")
        case .scroll: String(localized: "Recorrer la página")
        case .undo: String(localized: "Deshacer y rehacer")
        case .cursor: String(localized: "Mover el cursor del texto")
        }
    }
    var symbol: String {
        switch self {
        case .volume: "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        case .seek: "goforward"
        case .track: "forward.end.fill"
        case .desktop: "rectangle.split.3x1.fill"
        case .windows: "macwindow.on.rectangle"
        case .keyboardLight: "light.max"
        case .tabs: "square.on.square"
        case .scroll: "arrow.up.and.down.text.horizontal"
        case .undo: "arrow.uturn.backward"
        case .cursor: "character.cursor.ibeam"
        }
    }
}
extension EdgeActions.Speed {
    var name: String {
        switch self {
        case .slow: String(localized: "Suave")
        case .normal: String(localized: "Normal")
        case .fast: String(localized: "Rápida")
        }
    }
}
extension EdgeActions.Tap: TrackpadAction {
    var name: String {
        switch self {
        case .playPause: String(localized: "Pausar o reanudar")
        case .next: String(localized: "Canción siguiente")
        case .previous: String(localized: "Canción anterior")
        case .mute: String(localized: "Silenciar")
        case .lastWindow: String(localized: "Ventana anterior")
        case .missionControl: String(localized: "Mission Control")
        case .lockScreen: String(localized: "Bloquear la pantalla")
        }
    }
    var symbol: String {
        switch self {
        case .playPause: "playpause.fill"
        case .next: "forward.end.fill"
        case .previous: "backward.end.fill"
        case .mute: "speaker.slash.fill"
        case .lastWindow: "arrow.uturn.backward"
        case .missionControl: "rectangle.3.group.fill"
        case .lockScreen: "lock.fill"
        }
    }
}

/// Las opciones de un menú, con «Apagado» delante.
private struct ActionItems<Action: TrackpadAction>: View {
    let title: String
    @Binding var action: Action?
    var body: some View {
        Picker(title, selection: $action) {
            Text("Apagado").tag(Action?.none)
            Divider()
            ForEach(Array(Action.allCases), id: \.self) { Label($0.name, systemImage: $0.symbol).tag(Action?.some($0)) }
        }
        .pickerStyle(.inline).labelsHidden()
    }
}

/// Dibujo del trackpad y una lista: cada borde y cada esquina se puede cambiar en los dos sitios.
struct TrackpadMap: View {
    @Environment(\.theme) private var theme
    @Binding var actions: EdgeActions
    @State private var hovered: AnyHashable?

    private static let size = CGSize(width: 288, height: 184), side = 38.0, gap = 5.0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            map.frame(maxWidth: .infinity)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 28) { lists }
                VStack(alignment: .leading, spacing: 16) { lists }
            }
        }
    }

    @ViewBuilder private var lists: some View {
        list(String(localized: "Bordes: desliza un dedo"), EdgeSlide.Edge.allCases, \.name) { $actions.edges[$0] }
        list(String(localized: "Esquinas: toca dos veces"), CornerTap.Corner.allCases, \.name) { $actions.corners[$0] }
    }

    private var map: some View {
        let side = Self.side, gap = Self.gap, long = CGSize(width: Self.size.width - 2 * side - 4 * gap, height: Self.size.height - 2 * side - 4 * gap)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: gap) {
            HStack(spacing: gap) { corner(.topLeft); edge(.top, long.width, side); corner(.topRight) }
            HStack(spacing: gap) { edge(.left, side, long.height); Color.clear.frame(width: long.width, height: long.height); edge(.right, side, long.height) }
            HStack(spacing: gap) { corner(.bottomLeft); edge(.bottom, long.width, side); corner(.bottomRight) }
        }
        .padding(gap).background(theme.track, in: shape).contrastBorder(shape)
        // La lista de debajo dice lo mismo y se recorre mejor.
        .accessibilityHidden(true)
    }
    private func edge(_ edge: EdgeSlide.Edge, _ width: Double, _ height: Double) -> some View { zone(edge, edge.name, $actions.edges[edge], width, height) }
    private func corner(_ corner: CornerTap.Corner) -> some View { zone(corner, corner.name, $actions.corners[corner], Self.side, Self.side) }

    private func zone<Action: TrackpadAction>(_ place: some Hashable, _ name: String, _ action: Binding<Action?>, _ width: Double, _ height: Double) -> some View {
        let isOn = action.wrappedValue != nil, isHovered = hovered == AnyHashable(place)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Menu { ActionItems(title: name, action: action) } label: {
            Image(systemName: action.wrappedValue?.symbol ?? "minus").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isOn ? Palette.ink : Palette.muted)
                .frame(width: width, height: height)
                .background(isOn ? theme.glow : theme.card, in: shape)
                .overlay { if isHovered { shape.strokeBorder(theme.accent, lineWidth: 2) } }
                .contentShape(shape)
        }
        .menuStyle(.button).buttonStyle(BareStyle()).menuIndicator(.hidden).focusable(false)
        .onHover { if $0 { hovered = place } else if hovered == AnyHashable(place) { hovered = nil } }
        .help("\(name): \(action.wrappedValue?.name ?? String(localized: "Apagado"))")
    }

    private func list<Place: Hashable, Action: TrackpadAction>(_ title: String, _ places: [Place], _ name: KeyPath<Place, String>, _ action: @escaping (Place) -> Binding<Action?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).lettering(.strong)
            ForEach(places, id: \.self) { place in
                let action = action(place)
                HStack(spacing: 8) {
                    Text(place[keyPath: name]).foregroundStyle(hovered == AnyHashable(place) ? Palette.ink : Palette.muted).fixedSize().accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Menu { ActionItems(title: place[keyPath: name], action: action) } label: {
                        HStack(spacing: 6) {
                            Text(action.wrappedValue?.name ?? String(localized: "Apagado")).lineLimit(1)
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                        }
                    }
                    .menuStyle(.button).buttonStyle(.pill).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("\(title). \(place[keyPath: name])").accessibilityValue(action.wrappedValue?.name ?? String(localized: "Apagado"))
                }
                .frame(height: 30)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
