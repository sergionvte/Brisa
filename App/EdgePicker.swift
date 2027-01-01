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
        fileprivate(set) var replaces = false

        var clip: Clip? { pick.chosen.flatMap { clips.indices.contains($0) ? clips[$0] : nil } }
        var minutes: Int? { pick.chosen.map { Countdown.choices[$0] } }
    }

    let model = Model()
    private let store: ClipStore, countdown: Countdown
    private var panel: NSPanel?
    private var isPicking = false
    /// Con Esc: el resto del gesto ya no cuenta.
    private var isCancelled = false
    private var closing: Task<Void, Never>?
    private lazy var escape = GlobalShortcut(.cancelPick) { [weak self] in self?.cancel() }

    init(store: ClipStore = .shared, countdown: Countdown = .shared) { (self.store, self.countdown) = (store, countdown) }

    func slide(_ kind: Kind, _ steps: Int) {
        if !isPicking { begin(kind) }
        guard !isCancelled else { return }
        model.pick.move(steps)
        show()
        announce()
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
            guard let minutes = model.minutes else {
                countdown.stop()
                return close()
            }
            countdown.start(minutes: minutes)
            model.startedUntil = countdown.end
            announce()
            // El tiempo justo de ver a qué hora acaba.
            closing = Task { [weak self] in
                guard (try? await Task.sleep(for: .seconds(1.6))) != nil else { return }
                self?.close()
            }
        }
    }

    private func begin(_ kind: Kind) {
        closing?.cancel()
        (isPicking, isCancelled) = (true, false)
        (model.kind, model.problem, model.startedUntil, model.replaces) = (kind, nil, nil, countdown.end != nil)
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
            model.pick = EdgePick(count: Countdown.choices.count)
        }
        _ = escape.set(SwitchShortcut(keyCode: UInt16(kVK_Escape), modifiers: []))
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
        .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: model.pick.index)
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
        let minutes = model.minutes, part = model.startedUntil != nil ? 1 : Double(model.pick.index + 1) / Double(max(model.pick.count, 1))
        return HStack(spacing: 20) {
            ZStack {
                Circle().stroke(theme.track, lineWidth: 9)
                Circle().trim(from: 0, to: part).stroke(theme.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: minutes == nil ? "xmark" : model.startedUntil == nil ? "timer" : "checkmark").font(.system(size: 24, weight: .semibold)).foregroundStyle(theme.accent)
            }
            .frame(width: 78, height: 78)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lettering(.title).lineLimit(1)
                Text(line).foregroundStyle(Palette.muted).lineLimit(1)
            }
            // El mismo ancho con un minuto que con hora y media.
            .frame(width: 230, alignment: .leading)
        }
        .padding(6)
    }
    private var title: String { model.minutes.map { Countdown.text($0) } ?? String(localized: "Sin temporizador") }
    private var line: String {
        if let end = model.startedUntil { return String(localized: "En marcha. Acaba: \(end.formatted(date: .omitted, time: .shortened))") }
        if model.minutes != nil { return String(localized: "Levanta el dedo para empezar") }
        return model.replaces ? String(localized: "Levanta el dedo para quitarlo") : String(localized: "Levanta el dedo para dejarlo")
    }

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
        if model.kind == .timer { return model.startedUntil == nil ? view.title : view.title + ". " + view.line }
        return model.clip.map { $0.preview.isEmpty ? detail($0) : $0.preview } ?? String(localized: "Nada")
    }
}

// MARK: Al acabar el temporizador

/// La tarjeta que sale al acabar. No pide permiso de notificaciones, y se queda hasta que se cierra.
@MainActor final class CountdownAlert {
    static let shared = CountdownAlert()
    private var panel: NSPanel?
    private var ringing: Task<Void, Never>?

    func show(minutes: Int) {
        close()
        guard let screen = NSScreen.main else { return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .utilityWindow)
        let view = NSHostingView(rootView: CountdownAlertView(minutes: minutes, more: { [weak self] in
            self?.close()
            Countdown.shared.start(minutes: 5)
        }, close: { [weak self] in self?.close() }).themed()), size = view.fittingSize, area = screen.visibleFrame
        panel.contentView = view
        // Donde salen los avisos de macOS.
        panel.setFrame(NSRect(x: area.maxX - size.width - 16, y: area.maxY - size.height - 12, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        self.panel = panel
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [.announcement: String(localized: "Se acabó el tiempo"), .priority: NSAccessibilityPriorityLevel.high.rawValue])
        // Tres veces, y ya: nada que siga sonando si no hay nadie.
        ringing = Task {
            for _ in 0..<3 {
                NSSound(named: "Glass")?.play()
                guard (try? await Task.sleep(for: .seconds(1.4))) != nil else { return }
            }
        }
    }
    func close() {
        ringing?.cancel()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }
}

struct CountdownAlertView: View {
    @Environment(\.theme) private var theme
    let minutes: Int
    let more: () -> Void, close: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "timer").font(.system(size: 26, weight: .semibold)).foregroundStyle(theme.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Se acabó el tiempo").lettering(.section)
                    Text("Temporizador de \(Countdown.text(minutes))").foregroundStyle(Palette.muted)
                }
            }
            HStack(spacing: 8) {
                Button("5 min más", action: more)
                Button("Listo", action: close)
            }
            .buttonStyle(.pill)
        }
        .padding(18).frame(minWidth: 270, alignment: .leading).background(theme.card, in: shape).contrastBorder(shape).environment(\.isOnCard, true).fixedSize()
    }
}
