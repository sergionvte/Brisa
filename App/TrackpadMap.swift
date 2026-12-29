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
        case .notes: String(localized: "Ver las notas")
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
        case .notes: "note.text"
        }
    }
}

/// Lo elegido en un borde o una esquina. En una app, `nil` es «como en todas».
@MainActor private struct Slot<Action: TrackpadAction & Sendable> {
    @Binding var choice: EdgeActions.Choice<Action>?
    /// Lo que hace en todas; solo cuenta en una app.
    let shared: Action?
    let isApp: Bool

    var isOwn: Bool { isApp && choice != nil }
    var action: Action? { choice == nil ? shared : choice?.action }
    var name: String { action?.name ?? String(localized: "Apagado") }
    var sharedName: String { String(localized: "Como en todas: \(shared?.name ?? String(localized: "Apagado"))") }
}

/// Las opciones de un menú, con «Apagado» delante y, en una app, «Como en todas» antes.
private struct ActionItems<Action: TrackpadAction & Sendable>: View {
    let title: String
    let slot: Slot<Action>
    var body: some View {
        Picker(title, selection: slot.$choice) {
            if slot.isApp {
                Text(slot.sharedName).tag(EdgeActions.Choice<Action>?.none)
                Divider()
            }
            Text("Apagado").tag(EdgeActions.Choice<Action>?.some(.off))
            Divider()
            ForEach(Array(Action.allCases), id: \.self) { Label($0.name, systemImage: $0.symbol).tag(EdgeActions.Choice<Action>?.some(.does($0))) }
        }
        .pickerStyle(.inline).labelsHidden()
    }
}

/// Dibujo del trackpad y una lista: cada borde y cada esquina se puede cambiar en los dos sitios. Encima, para todas las apps o solo para una.
struct TrackpadMap: View {
    @Environment(\.theme) private var theme
    @Binding var actions: EdgeActions
    @State private var hovered: AnyHashable?
    @State private var selected: String?

    private static let size = CGSize(width: 288, height: 184), side = 38.0, gap = 5.0

    private var app: EdgeActions.App? { actions.apps.first { $0.id == selected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EdgeAppsRow(actions: $actions, selected: $selected)
            map.frame(maxWidth: .infinity)
            Columns(spacing: 28, lineSpacing: 16) { lists }
            if let app {
                HStack(spacing: 12) {
                    Text("Lo marcado solo cambia con \(app.name) delante.").foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Quitar \(app.name)") {
                        actions.apps.removeAll { $0.id == app.id }
                        selected = nil
                    }
                    .buttonStyle(.pill)
                }
            } else {
                Columns(spacing: 28, lineSpacing: 10) { flicks }
            }
        }
    }

    @ViewBuilder private var lists: some View {
        list(String(localized: "Bordes: desliza un dedo"), EdgeSlide.Edge.allCases, \.name, edgeSlot)
        list(String(localized: "Esquinas: toca dos veces"), CornerTap.Corner.allCases, \.name, cornerSlot)
    }

    /// Aún en pruebas: vale para todas las apps y viene apagado.
    @ViewBuilder private var flicks: some View {
        list(String(localized: "Hacia dentro (en pruebas)"), EdgeSlide.Edge.allCases, \.name) { edge in
            Slot(choice: Binding { actions.flicks[edge].map { .does($0) } ?? .off } set: { actions.flicks[edge] = $0?.action }, shared: nil, isApp: false)
        }
        Text("Entra desde el borde hacia el centro con un dedo, rápido y recto, y levántalo. Se parece a mover el puntero: si salta sin querer, apágalo.")
            .foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func edgeSlot(_ edge: EdgeSlide.Edge) -> Slot<EdgeActions.Slide> { slot(edge, \.edges, \.edges) }
    private func cornerSlot(_ corner: CornerTap.Corner) -> Slot<EdgeActions.Tap> { slot(corner, \.corners, \.corners) }

    private func slot<Place: Hashable, Action: TrackpadAction & Sendable>(_ place: Place, _ all: WritableKeyPath<EdgeActions, [Place: Action]>,
                                                                         _ own: WritableKeyPath<EdgeActions.App, [Place: EdgeActions.Choice<Action>]>) -> Slot<Action> {
        let shared = actions[keyPath: all][place]
        guard let app else {
            return Slot(choice: Binding { shared.map { .does($0) } ?? .off } set: { actions[keyPath: all][place] = $0?.action }, shared: nil, isApp: false)
        }
        return Slot(choice: Binding { app[keyPath: own][place] } set: { choice in
            guard let index = actions.apps.firstIndex(where: { $0.id == app.id }) else { return }
            actions.apps[index][keyPath: own][place] = choice
        }, shared: shared, isApp: true)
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
    private func edge(_ edge: EdgeSlide.Edge, _ width: Double, _ height: Double) -> some View { zone(edge, edge.name, edgeSlot(edge), width, height) }
    private func corner(_ corner: CornerTap.Corner) -> some View { zone(corner, corner.name, cornerSlot(corner), Self.side, Self.side) }

    /// El color marca lo que hace algo; en una app, solo lo que cambia en ella.
    private func zone<Action>(_ place: some Hashable, _ name: String, _ slot: Slot<Action>, _ width: Double, _ height: Double) -> some View {
        let isOn = slot.isApp ? slot.isOwn : slot.action != nil, isHovered = hovered == AnyHashable(place)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Menu { ActionItems(title: name, slot: slot) } label: {
            Image(systemName: slot.action?.symbol ?? "minus").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isOn ? Palette.ink : Palette.muted)
                .frame(width: width, height: height)
                .background(isOn ? theme.glow : theme.card, in: shape)
                .overlay { if isHovered { shape.strokeBorder(theme.accent, lineWidth: 2) } }
                .contentShape(shape)
        }
        .menuStyle(.button).buttonStyle(BareStyle()).menuIndicator(.hidden).focusable(false)
        .onHover { if $0 { hovered = place } else if hovered == AnyHashable(place) { hovered = nil } }
        .help("\(name): \(slot.name)")
    }

    private func list<Place: Hashable, Action>(_ title: String, _ places: [Place], _ name: KeyPath<Place, String>, _ slot: @escaping (Place) -> Slot<Action>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).lettering(.strong)
            ForEach(places, id: \.self) { place in
                let slot = slot(place), isShared = slot.isApp && !slot.isOwn
                HStack(spacing: 8) {
                    Text(place[keyPath: name]).foregroundStyle(hovered == AnyHashable(place) ? Palette.ink : Palette.muted).fixedSize().accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Menu { ActionItems(title: place[keyPath: name], slot: slot) } label: {
                        HStack(spacing: 6) {
                            if slot.isOwn { Circle().fill(theme.accent).frame(width: 6, height: 6) }
                            Text(slot.name).lineLimit(1).foregroundStyle(isShared ? Palette.muted : Palette.ink)
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(isShared ? Palette.muted : Palette.ink)
                        }
                    }
                    .menuStyle(.button).buttonStyle(.pill).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("\(title). \(place[keyPath: name])").accessibilityValue(isShared ? slot.sharedName : slot.name)
                }
                .frame(height: 30)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Columnas iguales si caben, y si no, una debajo de otra. `ViewThatFits` haría las dos versiones enteras para quedarse con una.
private struct Columns: Layout {
    let spacing: Double, lineSpacing: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width, sizes = sizes(subviews, in: width)
        let height = isWide(width, subviews) ? sizes.map(\.height).max() ?? 0 : sizes.map(\.height).reduce(0, +) + lineSpacing * Double(max(0, sizes.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var origin = bounds.origin
        for (view, size) in zip(subviews, sizes(subviews, in: bounds.width)) {
            view.place(at: origin, proposal: ProposedViewSize(size))
            if isWide(bounds.width, subviews) { origin.x += size.width + spacing } else { origin.y += size.height + lineSpacing }
        }
    }

    private func column(_ width: Double, _ count: Int) -> Double { (width - spacing * Double(count - 1)) / Double(max(1, count)) }
    /// Con un ancho de cero, cada columna dice lo mínimo que necesita.
    private func isWide(_ width: Double, _ views: Subviews) -> Bool { views.allSatisfy { $0.sizeThatFits(.zero).width <= column(width, views.count) } }
    private func sizes(_ views: Subviews, in width: Double) -> [CGSize] {
        let column = isWide(width, views) ? column(width, views.count) : width
        return views.map { CGSize(width: column, height: $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height) }
    }
}
