import Carbon.HIToolbox
import SwiftUI

/// Lo que se elige con un dedo en un borde del trackpad y se hace al levantarlo: pegar algo copiado o poner un temporizador.
@MainActor final class EdgePicker {
    enum Kind { case clips, timer }
    enum Problem { case isOff, needsPermission, isEmpty }

    @MainActor @Observable final class Model {
        fileprivate(set) var kind = Kind.clips
        fileprivate(set) var pick = EdgePick(count: 0)
        fileprivate(set) var clips: [Clip] = []
        fileprivate(set) var problem: Problem?
        /// El temporizador acaba de empezar: a qué hora acaba.
        fileprivate(set) var startedUntil: Date?
        /// Se acaba de quitar el que había.
        fileprivate(set) var isRemoved = false
        /// Los minutos que le quedan al que está en marcha.
        fileprivate(set) var left = 0
        fileprivate(set) var replaces = false

        var clip: Clip? { pick.chosen.flatMap { clips.indices.contains($0) ? clips[$0] : nil } }
        fileprivate(set) var time = TimerPick()
    }

    let model = Model()
    private let store: ClipStore, countdown: Countdown
    private var panel: NSPanel?
    private var isPicking = false
    /// Lo elegido antes del último paso.
    private var before: (pick: EdgePick, time: TimerPick)?
    /// Con Esc: el resto del gesto ya no cuenta.
    private var isCancelled = false
    private var closing: Task<Void, Never>?, watching: Task<Void, Never>?
    private let isFine: () -> Bool
    private lazy var escape = GlobalShortcut(.cancelPick) { [weak self] in self?.cancel() }

    init(store: ClipStore = .shared, countdown: Countdown = .shared, isFine: @escaping () -> Bool = EdgeControl.isOptionDown) { (self.store, self.countdown, self.isFine) = (store, countdown, isFine) }

    func slide(_ kind: Kind, _ steps: Int) {
        if !isPicking { begin(kind) }
        guard !isCancelled else { return }
        before = (model.pick, model.time)
        if kind == .timer { model.time.move(steps, isFine: isFine()) } else { model.pick.move(steps) }
        show()
        announce()
    }

    /// El último paso fue al levantar el dedo, sin querer.
    func takeBackStep() {
        guard isPicking, !isCancelled, let before else { return }
        (model.pick, model.time) = before
    }

    /// Solo elige al levantar el dedo. Apartarlo del borde o apoyar otro es arrepentirse. `pastes` es si se puede escribir ahora.
    func end(isLifted: Bool, pastes: Bool = true) {
        guard isPicking else { return }
        isPicking = false
        _ = escape.set(nil)
        guard isLifted, !isCancelled, model.problem == nil else { return close() }
        switch model.kind {
        case .clips:
            guard let clip = model.clip else { return close() }
            close()
            guard store.use(clip.id) else { return NSSound.beep() }
            store.raise(clip.id)
            if pastes { Shortcuts.paste() }
        case .timer:
            guard let seconds = model.time.seconds else {
                guard countdown.end != nil else { return close() }
                countdown.stop()
                model.isRemoved = true
                announce()
                return close(after: 1)
            }
            countdown.start(seconds: seconds)
            model.startedUntil = countdown.end
            announce()
            // El tiempo justo de ver a qué hora acaba.
            close(after: 1.6)
        }
    }
    private func close(after seconds: Double) {
        closing = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
            self?.close()
        }
    }

    private func begin(_ kind: Kind) {
        closing?.cancel()
        watching?.cancel()
        (isPicking, isCancelled) = (true, false)
        (model.kind, model.problem, model.startedUntil, model.replaces) = (kind, nil, nil, countdown.end != nil)
        (model.isRemoved, model.left, before) = (false, countdown.minutesLeft, nil)
        switch kind {
        case .clips:
            store.look()
            take()
            // Lo que se acaba de copiar puede estar aún leyéndose.
            Task { [weak self] in
                await self?.store.settle()
                guard let self, isPicking, model.kind == .clips, model.pick.index == 0, model.clips != store.items else { return }
                let way = model.pick.way
                take()
                model.pick.move(way)
            }
        case .timer:
            model.clips = []
            model.time = TimerPick(replaces: model.replaces)
            followOption()
        }
        _ = escape.set(SwitchShortcut(keyCode: UInt16(kVK_Escape), modifiers: []))
    }
    /// Con el dedo quieto también cambia al pulsar ⌥. Solo mira mientras dura el gesto: avisar de las teclas pediría permiso de Accesibilidad.
    private func followOption() {
        watching = Task { [weak self] in
            while (try? await Task.sleep(for: .milliseconds(50))) != nil {
                guard let self, isPicking, !isCancelled else { return }
                var time = model.time
                time.refine(isFine())
                guard time != model.time else { continue }
                model.time = time
                announce()
            }
        }
    }
    private func take() {
        model.clips = store.items
        model.pick = EdgePick(count: model.clips.count)
        model.problem = !store.isOn ? .isOff : store.isDenied ? .needsPermission : model.clips.isEmpty ? .isEmpty : nil
    }

    private func cancel() {
        isCancelled = true
        close()
    }

    private func close() {
        closing?.cancel()
        closing = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        model.clips = []
    }

    private func show() {
        guard panel == nil, let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow, panel.ignoresMouseEvents) = (false, .clear, true, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .none)
        let view = NSHostingView(rootView: EdgePickerView(model: model).themed()), size = view.fittingSize, area = screen.visibleFrame
        panel.contentView = view
        // Abajo, donde salen los indicadores de macOS, para no tapar lo que se está haciendo.
        panel.setFrame(NSRect(x: (area.midX - size.width / 2).rounded(), y: (area.minY + area.height * 0.14).rounded(), width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func announce() {
        guard let panel, NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [.announcement: EdgePickerView.spoken(model), .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

struct EdgePickerView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: EdgePicker.Model

    /// Lo que mide la ficha elegida, y cada una de las demás con su hueco.
    private static let tile = CGSize(width: 210, height: 112), sliver = 9.0, gap = 4.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Group {
            if let problem = model.problem { message(problem) } else if model.kind == .clips { clips } else { timer }
        }
        .padding(16).background(theme.card, in: shape).contrastBorder(shape).environment(\.isOnCard, true).fixedSize()
        .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: model.pick.index).animation(reduceMotion ? nil : .snappy(duration: 0.16), value: model.time)
        .accessibilityElement(children: .ignore).accessibilityLabel(Self.spoken(model))
    }

    // MARK: Portapapeles

    private var clips: some View {
        // Hacia donde va el dedo van las fichas.
        let all = Array(model.clips.enumerated()), width = Self.tile.width + Double(max(all.count - 1, 0)) * (Self.sliver + Self.gap)
        return VStack(alignment: model.pick.way < 0 ? .trailing : .leading, spacing: 10) {
            HStack(spacing: Self.gap) { ForEach(model.pick.way < 0 ? all.reversed() : all, id: \.element.id) { index, clip in piece(clip, isChosen: index == model.pick.index) } }
                // Sin ninguna elegida, las demás no se mueven de sitio.
                .frame(width: width, height: Self.tile.height, alignment: model.pick.way < 0 ? .trailing : .leading)
            HStack(spacing: 16) {
                Text(model.clip.map(Self.detail) ?? "").foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
                Text(model.clip == nil ? "Levanta el dedo para no pegar nada" : "Levanta el dedo para pegar")
            }
            .lineLimit(1).frame(width: max(width, 380))
        }
    }

    @ViewBuilder private func piece(_ clip: Clip, isChosen: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: isChosen ? 12 : 4, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(isChosen ? theme.glow : Self.color(clip))
            if isChosen {
                VStack(alignment: .leading, spacing: 8) {
                    if clip.file != nil { ClipPicture(clip: clip, side: 180).id(clip.id) } else {
                        ClipPicture(clip: clip).frame(width: 22, height: 22)
                        Text(verbatim: clip.preview).font(.system(size: 13, weight: .medium)).lineLimit(3).truncationMode(clip.isLink ? .middle : .tail)
                    }
                }
                .padding(12).frame(width: Self.tile.width, height: Self.tile.height, alignment: .topLeading)
                shape.strokeBorder(theme.accent, lineWidth: 3)
            }
        }
        .frame(width: isChosen ? Self.tile.width : Self.sliver, height: isChosen ? Self.tile.height : Self.tile.height * 0.8)
        .clipShape(shape)
    }

    private static func color(_ clip: Clip) -> Color {
        switch clip.content {
        case .text: Note.Tint.violet.color
        case .link: Note.Tint.blue.color
        case .files: Note.Tint.amber.color
        case .image: Note.Tint.green.color
        }
    }
    private static func detail(_ clip: Clip) -> String { clip.detail ?? String(localized: "Texto") }

    // MARK: Temporizador

    private var timer: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(title).lettering(.title).monospacedDigit().lineLimit(1)
                Text(line).foregroundStyle(Palette.muted).lineLimit(1)
            }
            if model.startedUntil != nil { TimeRuler.full(theme.accent) } else if model.isRemoved { TimeRuler.full(Palette.muted.opacity(0.35)) } else { TimeRuler(model.time).id(model.time.fine == nil) }
        }
        .padding(.vertical, 2)
    }
    private var title: String { model.time.fine == nil ? name : model.time.seconds.map(Countdown.clock) ?? name }
    private var name: String { model.time.seconds.map { Countdown.text(seconds: $0) }
        ?? (model.isRemoved ? String(localized: "Temporizador quitado") : model.replaces ? String(localized: "Quitar el temporizador") : String(localized: "Sin temporizador")) }
    private var line: String {
        if let end = model.startedUntil { return String(localized: "En marcha. Acaba: \(Self.hour(end))") }
        // Un espacio, para que no cambie de alto.
        if model.isRemoved { return " " }
        // Lo que de verdad se quiere saber al elegir los minutos.
        if let seconds = model.time.seconds { return String(localized: "Acaba: \(Self.hour(.now + Double(seconds)))") }
        return model.replaces ? String(localized: "Quedan \(Countdown.text(model.left)). Levanta el dedo") : String(localized: "Levanta el dedo para dejarlo")
    }
    private static func hour(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    private func message(_ problem: EdgePicker.Problem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "clipboard").font(.system(size: 20)).foregroundStyle(theme.accent)
            Text(Self.text(problem)).lettering(.strong)
        }
        .padding(6)
    }
    private static func text(_ problem: EdgePicker.Problem) -> String {
        switch problem {
        case .isOff: String(localized: "Enciende «Historial del portapapeles» en Brisa")
        case .needsPermission: String(localized: "Falta un permiso de macOS")
        case .isEmpty: String(localized: "Nada copiado todavía")
        }
    }

    static func spoken(_ model: EdgePicker.Model) -> String {
        if let problem = model.problem { return text(problem) }
        let view = EdgePickerView(model: model)
        if model.kind == .timer { return model.startedUntil == nil ? view.name : view.name + ". " + view.line }
        return model.clip.map { $0.preview.isEmpty ? detail($0) : $0.preview } ?? String(localized: "Nada")
    }
}

/// El tiempo pasa bajo una marca fija: se ve qué viene después. Hacia donde va el dedo está lo siguiente.
private struct TimeRuler: View {
    static let size = CGSize(width: 288, height: 46)
    private static let step = 42.0
    @Environment(\.theme) private var theme
    let places: ClosedRange<Int>, index: Int, isMirrored: Bool
    /// Nulo: sin temporizador.
    let name: (Int) -> String?

    init(_ pick: TimerPick) {
        isMirrored = pick.minutes.way < 0
        if let fine = pick.fine {
            // Delante de los primeros segundos, no poner ninguno.
            (places, index) = (0...TimerPick.longest / TimerPick.step, fine / TimerPick.step)
            // El minuto entero, cuando toca; entre medias bastan los segundos.
            name = { place in
                guard place > 0 else { return nil }
                let (minutes, seconds) = (place * TimerPick.step).quotientAndRemainder(dividingBy: 60)
                return seconds == 0 ? "\(minutes):00" : ":" + (seconds < 10 ? "0" : "") + "\(seconds)"
            }
        } else {
            // Delante del primer minuto, no poner ninguno.
            (places, index) = (-1...Countdown.choices.count - 1, pick.minutes.index)
            name = { $0 < 0 ? nil : "\(Countdown.choices[$0])" }
        }
    }

    var body: some View {
        // Solo las que caben, y alguna más para que entren ya puestas: los segundos son más de mil.
        let near = Array(places.clamped(to: index - 7...index + 7)), side = isMirrored ? -1.0 : 1
        ZStack(alignment: .top) {
            ForEach(near, id: \.self) { place in
                let isChosen = place == index
                ZStack(alignment: .top) {
                    VStack(spacing: 6) {
                        Capsule().fill(Palette.muted).frame(width: 2, height: 12)
                        Group { if let name = name(place) { Text(verbatim: name) } else { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).frame(height: 15) } }
                            .font(.system(size: isChosen ? 15 : 12, weight: isChosen ? .semibold : .regular)).monospacedDigit().foregroundStyle(isChosen ? theme.accent : Palette.muted).fixedSize().frame(height: 18)
                    }
                    if place < places.upperBound {
                        HStack(spacing: Self.step / 4 - 2) { ForEach(0..<3, id: \.self) { _ in Capsule().fill(Palette.muted.opacity(0.35)).frame(width: 2, height: 7) } }.offset(x: Self.step / 2 * side)
                    }
                }
                .frame(width: Self.step).offset(x: Double(place - index) * Self.step * side).transition(.identity)
            }
        }
        .padding(.top, 5).frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
        .overlay(alignment: .top) { Capsule().fill(theme.accent).frame(width: 4, height: 21) }
    }

    /// Entera y encendida: ya está en marcha.
    static func full(_ color: Color) -> some View {
        HStack(spacing: 8) { ForEach(0..<27, id: \.self) { Capsule().fill(color).frame(width: 2.5, height: $0 % 4 == 1 ? 21 : 13) } }.frame(width: size.width, height: size.height)
    }
}

// MARK: Al acabar el temporizador

/// La tarjeta que sale al acabar. No pide permiso de notificaciones, y se queda hasta que se cierra.
@MainActor final class CountdownAlert {
    static let shared = CountdownAlert()
    private var panel: NSPanel?

    func show(seconds: Int) {
        close()
        guard let screen = NSScreen.main else { return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .utilityWindow)
        let view = NSHostingView(rootView: CountdownAlertView(seconds: seconds, more: { [weak self] in
            self?.close()
            Countdown.shared.start(seconds: 300)
        }, close: { [weak self] in self?.close() }).themed()), size = view.fittingSize, area = screen.visibleFrame
        panel.contentView = view
        // Donde salen los avisos de macOS.
        panel.setFrame(NSRect(x: area.maxX - size.width - 16, y: area.maxY - size.height - 12, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        self.panel = panel
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [.announcement: String(localized: "Se acabó el tiempo"), .priority: NSAccessibilityPriorityLevel.high.rawValue])
        // Como el Reloj, hasta que se cierra; si no hay nadie, un minuto.
        Ringer.play(.current, for: 60, isAlarm: true)
    }
    func close() {
        Ringer.stop()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }
}

struct CountdownAlertView: View {
    @Environment(\.theme) private var theme
    let seconds: Int
    let more: () -> Void, close: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text("Se acabó el tiempo").lettering(.section)
                Text("Temporizador de \(Countdown.text(seconds: seconds))").foregroundStyle(Palette.muted)
            }
            HStack(spacing: 8) {
                Button("5 min más", action: more).buttonStyle(.pill).controlSize(.large)
                Button("Listo", action: close).buttonStyle(.primaryPill)
            }
        }
        .padding(18).frame(minWidth: 270).background(theme.card, in: shape).contrastBorder(shape).environment(\.isOnCard, true).fixedSize()
    }
}
