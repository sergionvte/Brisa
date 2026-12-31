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

/// Lo elegido en una zona, sin importar si es de deslizar o de tocar. En una app, no tener nada propio es «como en todas».
@MainActor private struct Slot {
    struct Option: Sendable { let title: String, symbol: String?, isChosen: Bool, choose: @MainActor () -> Void }
    let name: String?, symbol: String?, effect: TrackpadDemo.Effect?
    /// En una app, si cambia algo respecto a todas.
    let isOwn: Bool
    /// «Como en todas: …», solo en una app.
    let shared: Option?
    let off: Option
    let actions: [Option]

    init<Action: TrackpadAction>(_ choice: EdgeActions.Choice<Action>?, shared: Action?, isApp: Bool, set: @escaping @MainActor (EdgeActions.Choice<Action>?) -> Void) {
        let action = isApp && choice == nil ? shared : choice?.action, off = String(localized: "Apagado")
        (name, symbol, isOwn) = (action?.name, action?.symbol, isApp && choice != nil)
        effect = (action as? EdgeActions.Slide).map { .slide($0) } ?? (action as? EdgeActions.Tap).map { .tap($0) }
        self.shared = isApp ? Option(title: String(localized: "Como en todas: \(shared?.name ?? off)"), symbol: nil, isChosen: choice == nil) { set(nil) } : nil
        self.off = Option(title: off, symbol: nil, isChosen: isApp ? choice == .off : action == nil) { set(.off) }
        actions = Action.allCases.map { option in Option(title: option.name, symbol: option.symbol, isChosen: choice == .does(option)) { set(.does(option)) } }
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
    private let choose: @MainActor () -> Void
    init(_ option: Slot.Option) {
        choose = option.choose
        super.init(title: option.title, action: #selector(run), keyEquivalent: "")
        target = self
        state = option.isChosen ? .on : .off
        image = option.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
    }
    required init(coder: NSCoder) { fatalError("Se crea con init(_:)") }
    @MainActor @objc private func run() { choose() }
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
    /// El gesto que se está enseñando. `run` cambia para poder repetir el mismo.
    @State private var demo: (zone: TrackpadZone, effect: TrackpadDemo.Effect)?
    @State private var run = 0
    /// El último que enseñó «Ver cómo se usa».
    @State private var shown: TrackpadZone?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    static let margin = 12.0

    private var app: EdgeActions.App? { actions.apps.first { $0.id == selected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EdgeAppsRow(actions: $actions, selected: $selected)
            map.frame(maxWidth: 640).frame(maxWidth: .infinity)
            Button("Ver cómo se usa") { showNext() }.buttonStyle(.pill).frame(maxWidth: .infinity).accessibilityHidden(true)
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
                Text("Entra desde el borde hacia el centro con un dedo, rápido y recto, y levántalo. Se parece a mover el puntero: si salta sin querer, apágalo.")
                    .foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { if !reduceMotion { showNext() } }
        .onChange(of: selected) {
            demo = nil
            if selected != nil, case .flick(let edge) = cursor { cursor = .edge(edge) }
        }
    }

    private func show(_ zone: TrackpadZone) {
        guard let effect = slot(zone).effect else { return }
        demo = (zone, effect)
        run += 1
    }

    /// El siguiente de los que hacen algo. Sin ninguno elegido, un ejemplo.
    private func showNext() {
        let used = TrackpadZone.all(inApp: app != nil).filter { slot($0).effect != nil }
        guard let first = used.first else {
            demo = (.edge(.right), .slide(.volume))
            run += 1
            return
        }
        let last = shown.flatMap { used.firstIndex(of: $0) }
        let next = last.map { used[($0 + 1) % used.count] } ?? first
        shown = next
        show(next)
    }

    private var map: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous), zones = TrackpadZone.all(inApp: app != nil)
        return ZStack(alignment: .topLeading) {
            MenuAnchor(view: anchor).accessibilityHidden(true)
            ForEach(Array(zones.enumerated()), id: \.element) { index, zone in
                let frame = zone.frame(in: size)
                ZoneButton(zone: zone, slot: slot(zone), app: app?.name, isCurrent: isFocused && cursor == zone) { open(zone) }
                    .frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
                    .accessibilitySortPriority(Double(zones.count - index))
            }
            if app == nil {
                let top = TrackpadZone.flick(.top).frame(in: size), last = TrackpadZone.flick(.bottom).frame(in: size)
                Text("Hacia dentro (en pruebas)").lettering(.caption).foregroundStyle(Palette.muted)
                    .frame(width: last.maxX - top.minX, height: TrackpadZone.caption).offset(x: top.minX, y: top.minY - TrackpadZone.caption)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: 296)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .padding(Self.margin).background(theme.track, in: shape).contrastBorder(shape)
        // Encima y sin ocupar sitio: dentro, ensancharía el trackpad y con él la ventana.
        .overlay {
            if let demo {
                let turn = run
                // El que se corta para enseñar otro también avisa al irse: solo cuenta el de ahora.
                TrackpadDemo(zone: demo.zone, effect: demo.effect) { if run == turn { self.demo = nil } }.id(run)
            }
        }
        // Tab entra en el dibujo entero y las flechas lo recorren.
        .focusable().focusEffectDisabled().focused($isFocused)
        .onMoveCommand { direction in
            let way: TrackpadZone.Direction? = switch direction { case .up: .up; case .down: .down; case .left: .left; case .right: .right; @unknown default: nil }
            if let way { cursor = cursor.next(way, in: size, inApp: app != nil) }
        }
        .onKeyPress(keys: [.space, .return]) { _ in
            open(cursor)
            return .handled
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Trackpad")
    }

    private func open(_ zone: TrackpadZone) {
        cursor = zone
        demo = nil
        let slot = slot(zone), frame = zone.frame(in: size), anchor = anchor
        // En la siguiente vuelta, para que el botón no se quede hundido mientras el menú está abierto.
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                let menu = slot.menu()
                menu.minimumWidth = frame.width
                // Al elegir algo, un dedo enseña cómo se hace.
                if menu.popUp(positioning: nil, at: NSPoint(x: frame.minX, y: frame.maxY + 4), in: anchor) { show(zone) }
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
        case .flick(let edge): "\(String(localized: "Hacia dentro (en pruebas)")). \(edge.name)"
        }
    }
    /// Hacia dónde va el dedo al entrar.
    var arrow: String? {
        guard case .flick(let edge) = self else { return nil }
        return switch edge { case .top: "arrow.down"; case .bottom: "arrow.up"; case .left: "arrow.right"; case .right: "arrow.left" }
    }
}

/// Una zona: lo que hace, y rellena si hace algo. Con una app elegida, solo se rellena lo que cambia en ella.
private struct ZoneButton: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false
    let zone: TrackpadZone, slot: Slot, app: String?, isCurrent: Bool
    let open: () -> Void

    var body: some View {
        let isOn = app == nil ? slot.name != nil : slot.isOwn, isEmpty = app == nil && slot.name == nil
        let shape = RoundedRectangle(cornerRadius: zone.arrow == nil ? 13 : 10, style: .continuous)
        Button(action: open) {
            VStack(spacing: 4) {
                if zone.arrow == nil, let symbol = slot.symbol { Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(height: 17) }
                HStack(spacing: 6) {
                    if let arrow = zone.arrow { Image(systemName: arrow).font(.system(size: 11, weight: .semibold)) } else if isEmpty { Image(systemName: "plus").font(.system(size: 11, weight: .semibold)) }
                    if slot.isOwn { Circle().fill(theme.accent).frame(width: 6, height: 6) }
                    Text(slot.name ?? (isEmpty ? String(localized: "Elegir") : slot.off.title))
                        .font(.system(size: zone.arrow == nil ? 13 : 12, weight: isOn ? .semibold : .regular)).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.center)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                if slot.isOwn, let app { Text(app).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(1) }
            }
            .padding(.horizontal, 8).frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(isOn || isHovered ? Palette.ink : Palette.muted)
            .background { if isOn { shape.fill(theme.glow) } else if !isEmpty { shape.fill(theme.card) } else { shape.strokeBorder(Palette.muted.opacity(0.45)) } }
            .contrastBorder(shape)
            .overlay { if isCurrent || isHovered { shape.strokeBorder(theme.accent, lineWidth: isCurrent ? 3 : 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(BareStyle()).focusable(false).onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(zone.spokenName).accessibilityValue(slot.spoken).accessibilityHint("Abre un menú").accessibilityAction(.default, open)
        .help(zone.spokenName)
    }
}
