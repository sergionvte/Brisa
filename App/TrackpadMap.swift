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
protocol TrackpadAction: Hashable, CaseIterable, Sendable {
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
        case .clips: String(localized: "Pegar algo copiado")
        case .timer: String(localized: "Poner un temporizador")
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
        case .clips: "clipboard"
        case .timer: "timer"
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

/// Lo elegido en una zona, sin importar si es de deslizar o de tocar. En una app, no tener nada propio es «como en todas».
@MainActor private struct Slot {
    struct Option: Sendable { let title: String, symbol: String?, effect: GestureScene.Effect, isChosen: Bool, choose: @MainActor () -> Void }
    let name: String?, symbol: String?, effect: GestureScene.Effect
    /// En una app, si cambia algo respecto a todas.
    let isOwn: Bool
    /// «Como en todas: …», solo en una app.
    let shared: Option?
    let off: Option
    let actions: [Option]

    init<Action: TrackpadAction>(_ choice: EdgeActions.Choice<Action>?, shared: Action?, isApp: Bool, set: @escaping @MainActor (EdgeActions.Choice<Action>?) -> Void) {
        let action = isApp && choice == nil ? shared : choice?.action, off = String(localized: "Apagado")
        (name, symbol, isOwn) = (action?.name, action?.symbol, isApp && choice != nil)
        func effect(_ action: Action?) -> GestureScene.Effect {
            (action as? EdgeActions.Slide).map { .slide($0) } ?? (action as? EdgeActions.Tap).map { .tap($0) } ?? .off
        }
        self.effect = effect(action)
        self.shared = isApp ? Option(title: String(localized: "Como en todas: \(shared?.name ?? off)"), symbol: nil, effect: effect(shared), isChosen: choice == nil) { set(nil) } : nil
        self.off = Option(title: off, symbol: nil, effect: .off, isChosen: isApp ? choice == .off : action == nil) { set(.off) }
        actions = Action.allCases.map { option in Option(title: option.name, symbol: option.symbol, effect: effect(option), isChosen: choice == .does(option)) { set(.does(option)) } }
    }

    var spoken: String { !isOwn && shared != nil ? shared!.title : name ?? off.title }

    /// El menú se crea al abrirlo y se suelta al cerrarlo: con uno por zona siempre listo, la pantalla ocupaba más.
    func menu() -> NSMenu {
        let menu = NSMenu()
        if let shared { menu.items = [MenuChoice(shared), .separator()] }
        menu.items += [MenuChoice(off), .separator()] + actions.map { MenuChoice($0) }
        return menu
    }
}

private final class MenuChoice: NSMenuItem {
    let effect: GestureScene.Effect
    private let choose: @MainActor () -> Void
    init(_ option: Slot.Option) {
        (effect, choose) = (option.effect, option.choose)
        super.init(title: option.title, action: #selector(run), keyEquivalent: "")
        target = self
        state = option.isChosen ? .on : .off
        image = option.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
    }
    required init(coder: NSCoder) { fatalError("Se crea con init(_:)") }
    @MainActor @objc private func run() { choose() }
}

/// Avisa de la opción que se tiene delante, para enseñarla antes de elegirla.
private final class MenuPreview: NSObject, NSMenuDelegate {
    private let show: @MainActor (GestureScene.Effect) -> Void
    init(show: @escaping @MainActor (GestureScene.Effect) -> Void) { self.show = show }
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) { if let choice = item as? MenuChoice { show(choice.effect) } }
}

/// La vista de AppKit que hay detrás del dibujo: los menús necesitan una para saber dónde salir.
private struct MenuAnchor: NSViewRepresentable {
    final class Flipped: NSView { override var isFlipped: Bool { true } }
    let view: Flipped
    func makeNSView(context: Context) -> Flipped { view }
    func updateNSView(_ view: Flipped, context: Context) {}
}

/// El dibujo del trackpad es el control: cada zona dice lo que hace y se cambia ahí mismo. Encima, para todas las apps o solo para una.
struct TrackpadMap: View {
    @Environment(\.theme) private var theme
    @Binding var actions: EdgeActions
    @State private var selected: String?
    /// La zona en la que están las flechas del teclado.
    @State private var cursor = TrackpadZone.edge(.left)
    @State private var size = CGSize(width: 560, height: 296)
    @State private var anchor = MenuAnchor.Flipped()
    /// La zona que se enseña arriba y, con su menú abierto, la opción que se está mirando.
    @State private var shown: TrackpadZone?
    @State private var preview: GestureScene.Effect?
    @State private var hovering: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    private static let margin = 12.0

    private var app: EdgeActions.App? { actions.apps.first { $0.id == selected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EdgeAppsRow(actions: $actions, selected: $selected)
            TrackpadHowTo(zone: zone, effect: preview ?? slot(zone).effect)
            map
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
            } else if !actions.flicks.isEmpty {
                Text("Entra desde el borde hacia el centro con un dedo, rápido y recto, y levántalo sin frenar. El puntero vuelve a donde estaba.")
                    .foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: selected) {
            guard selected != nil else { return }
            // «Hacia dentro» no se puede cambiar por app.
            if case .flick(let edge) = cursor { cursor = .edge(edge) }
            if case .flick = shown { shown = nil }
        }
    }

    /// La zona elegida o, sin ninguna, la primera que haga algo.
    private var zone: TrackpadZone { shown ?? TrackpadZone.all(inApp: app != nil).first { slot($0).effect != .off } ?? .edge(.left) }

    private func show(_ zone: TrackpadZone, _ effect: GestureScene.Effect? = nil) {
        (shown, preview) = (zone, effect)
    }

    /// Con el puntero encima se ve su gesto, como en Ajustes del Sistema. Con una espera: al cruzar el dibujo no se enseña nada.
    private func hover(_ zone: TrackpadZone, _ isInside: Bool) {
        hovering?.cancel()
        guard isInside else { return }
        hovering = Task {
            try? await Task.sleep(for: .milliseconds(70))
            if !Task.isCancelled { show(zone) }
        }
    }

    private var map: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous), zones = TrackpadZone.all(inApp: app != nil)
        return ZStack(alignment: .topLeading) {
            MenuAnchor(view: anchor).accessibilityHidden(true)
            let pad = TrackpadZone.pad(in: size), surface = RoundedRectangle(cornerRadius: 20, style: .continuous)
            surface.fill(theme.card).overlay { surface.strokeBorder(Palette.ink, lineWidth: 2.5) }
                .frame(width: max(0, pad.width), height: max(0, pad.height)).offset(x: pad.minX, y: pad.minY).accessibilityHidden(true)
            ForEach(Array(zones.enumerated()), id: \.element) { index, zone in
                let frame = zone.frame(in: size)
                ZoneButton(zone: zone, size: size, slot: slot(zone), isApp: app != nil, isCurrent: isFocused && cursor == zone, isShown: zone == self.zone) { open(zone) }
                    // Antes de `offset`, que mueve el dibujo pero no la zona sensible de lo que venga después.
                    .frame(width: frame.width, height: frame.height).onHover { hover(zone, $0) }.offset(x: frame.minX, y: frame.minY)
                    .accessibilitySortPriority(Double(zones.count - index))
            }
            if app == nil {
                let left = TrackpadZone.flick(.left).frame(in: size), right = TrackpadZone.flick(.right).frame(in: size)
                Text("Hacia el centro: entra rápido").lettering(.caption).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.8).frame(width: max(0, right.maxX - left.minX), height: TrackpadZone.caption).offset(x: left.minX, y: left.minY - TrackpadZone.caption)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: 296)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .padding(Self.margin).background(theme.track, in: shape).contrastBorder(shape)
        // Tab entra en el dibujo entero y las flechas lo recorren.
        .focusable().focusEffectDisabled().focused($isFocused)
        .onMoveCommand { direction in
            let way: TrackpadZone.Direction? = switch direction { case .up: .up; case .down: .down; case .left: .left; case .right: .right; @unknown default: nil }
            guard let way else { return }
            cursor = cursor.next(way, in: size, inApp: app != nil)
            show(cursor)
        }
        .onKeyPress(keys: [.space, .return]) { _ in
            open(cursor)
            return .handled
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Trackpad")
    }

    private func open(_ zone: TrackpadZone) {
        cursor = zone
        hovering?.cancel()
        show(zone)
        let slot = slot(zone), frame = zone.label(in: size), anchor = anchor
        // En la siguiente vuelta, para que el botón no se quede hundido mientras el menú está abierto.
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                let menu = slot.menu()
                menu.minimumWidth = frame.width
                // Cada opción se ve arriba al pasar por ella. El menú no retiene a su delegado.
                let watcher = MenuPreview { show(zone, $0) }
                menu.delegate = watcher
                withExtendedLifetime(watcher) { _ = menu.popUp(positioning: nil, at: NSPoint(x: frame.minX, y: frame.maxY + 4), in: anchor) }
                // Lo elegido ya se está viendo; si se cierra sin elegir, vuelve lo que había.
                preview = nil
            }
        }
    }

    private func slot(_ zone: TrackpadZone) -> Slot {
        switch zone {
        case .edge(let edge): slot(edge, \.edges, \.edges)
        case .corner(let corner): slot(corner, \.corners, \.corners)
        case .flick(let edge): Slot(actions.flicks[edge].map { .does($0) } ?? .off, shared: nil, isApp: false) { actions.flicks[edge] = $0?.action }
        }
    }

    private func slot<Place: Hashable, Action: TrackpadAction & Sendable>(_ place: Place, _ all: WritableKeyPath<EdgeActions, [Place: Action]>,
                                                                         _ own: WritableKeyPath<EdgeActions.App, [Place: EdgeActions.Choice<Action>]>) -> Slot {
        let shared = actions[keyPath: all][place]
        guard let app else { return Slot(shared.map { .does($0) } ?? .off, shared: nil, isApp: false) { actions[keyPath: all][place] = $0?.action } }
        return Slot(app[keyPath: own][place], shared: shared, isApp: true) { choice in
            guard let index = actions.apps.firstIndex(where: { $0.id == app.id }) else { return }
            actions.apps[index][keyPath: own][place] = choice
        }
    }
}

private extension TrackpadZone {
    var spokenName: String {
        switch self {
        case .edge(let edge): "\(String(localized: "Bordes: desliza un dedo")). \(edge.name)"
        case .corner(let corner): "\(String(localized: "Esquinas: toca dos veces")). \(corner.name)"
        case .flick(let edge): "\(String(localized: "Hacia el centro: entra rápido")). \(edge.name)"
        }
    }
    /// Hacia dónde va el dedo al entrar.
    var arrow: String? {
        guard case .flick(let edge) = self else { return nil }
        return switch edge { case .top: "arrow.down"; case .bottom: "arrow.up"; case .left: "arrow.right"; case .right: "arrow.left" }
    }
}

/// Una zona: el nombre de lo que hace y su marca sobre el trackpad, de color si hace algo. Con una app elegida, solo lo que cambia en ella.
private struct ZoneButton: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false
    let zone: TrackpadZone, size: CGSize, slot: Slot, isApp: Bool, isCurrent: Bool, isShown: Bool
    let open: () -> Void

    private var isOn: Bool { isApp ? slot.isOwn : slot.name != nil }
    private var isEmpty: Bool { !isApp && slot.name == nil }
    /// Hacia el trackpad: los nombres de la izquierda acaban junto a él y los de la derecha empiezan.
    private var alignment: Alignment {
        switch zone {
        case .edge(.left), .corner(.topLeft), .corner(.bottomLeft): .trailing
        case .edge(.right), .corner(.topRight), .corner(.bottomRight): .leading
        default: .center
        }
    }

    var body: some View {
        let frame = zone.frame(in: size), label = zone.label(in: size), shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: open) {
            ZStack(alignment: .topLeading) {
                if let mark = zone.mark(in: size) { self.mark.frame(width: max(0, mark.width), height: max(0, mark.height)).offset(x: mark.minX - frame.minX, y: mark.minY - frame.minY) }
                name.padding(.horizontal, 8)
                    .background { if isShown || isHovered { shape.fill(theme.glow) } }
                    .overlay { if isCurrent || isShown { shape.strokeBorder(theme.accent, lineWidth: isCurrent ? 3 : 1.5) } }
                    .frame(width: max(0, label.width), height: max(0, label.height), alignment: alignment).offset(x: label.minX - frame.minX, y: label.minY - frame.minY)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(BareStyle()).focusable(false).onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(zone.spokenName).accessibilityValue(slot.spoken).accessibilityHint("Abre un menú").accessibilityAction(.default, open)
        .help(zone.spokenName)
    }

    /// Arriba y abajo los nombres van en una sola línea.
    private var isLine: Bool { zone == .edge(.top) || zone == .edge(.bottom) }

    private var name: some View {
        HStack(spacing: 6) {
            if let symbol = zone.arrow ?? slot.symbol ?? (isEmpty ? "plus" : nil) { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)) }
            if slot.isOwn { Circle().fill(theme.accent).frame(width: 6, height: 6) }
            Text(slot.name ?? (isEmpty ? String(localized: "Elegir") : slot.off.title))
                .font(.system(size: zone.arrow == nil ? 13 : 12, weight: isOn ? .semibold : .regular)).lineLimit(isLine ? 1 : 2).minimumScaleFactor(0.75)
                .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(isOn || isHovered || isShown ? Palette.ink : Palette.muted).padding(.vertical, isLine ? 0 : 3).frame(minHeight: 28)
    }

    /// Hueca si no hace nada: así se ve de un vistazo lo que queda libre.
    @ViewBuilder private var mark: some View {
        if isEmpty || (isApp && slot.name == nil) {
            Capsule().strokeBorder(isHovered || isShown ? theme.accent : Palette.muted, style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
        } else {
            Capsule().fill(isOn ? theme.accent : Palette.muted.opacity(0.6))
        }
    }
}
