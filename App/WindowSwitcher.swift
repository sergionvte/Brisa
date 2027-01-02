import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Cambiar de ventana manteniendo una tecla, como Alt + Tab en Windows. macOS solo avisa cuando se pulsa el atajo: Brisa no
/// recibe ninguna otra tecla, salvo las que se pulsen con el panel abierto. Mientras dura el gesto también avisa de ⌘, ⌥, ⌃ y Mayúsculas.
@MainActor final class WindowSwitcher {
    @MainActor @Observable final class Model {
        fileprivate(set) var items: [WindowItem] = []
        /// Se conservan entre un uso y otro para enseñarlas al momento; al abrir el panel se renuevan.
        fileprivate(set) var pictures: [CGWindowID: CGImage] = [:]
        fileprivate(set) var icons: [pid_t: NSImage] = [:]
        fileprivate(set) var grid = SwitcherGrid(shapes: [], width: 0, height: 0)
        fileprivate(set) var index = 0
    }

    /// Desde que se pulsa el atajo hasta que se suelta la tecla que se mantiene.
    private struct Session {
        let id = UUID()
        let start = Date.now
        /// Pulsaciones que llegaron antes que la lista de ventanas.
        var pending: Int
        var isReleased = false
        /// Lo lleva un dedo en el trackpad, no una tecla.
        var isSlide = false
        var isLoaded = false
        /// Donde estaba el puntero: hasta que se mueva, no elige nada.
        let pointer = NSEvent.mouseLocation
    }

    /// Un toque rápido cambia a la anterior sin que llegue a verse el panel.
    private static let showDelay = 0.05

    let model = Model()
    private var shortcut: SwitchShortcut?
    private var hotKeys: [EventHotKeyRef] = []
    /// Esc, solo mientras dura el gesto: cancela también antes de que salga el panel.
    private var cancelKeys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var session: Session?
    private var recent = RecentWindows()
    private var panel: NSPanel?
    private var watch: Timer?
    private var releaseMonitors: [Any] = []
    private var warming: Task<Void, Never>?
    private var isWarm = false
    private var repeating: Timer?
    private var keyMonitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var noting: Task<Void, Never>?
    private var focusing: Task<Void, Never>?

    // MARK: Encender y apagar

    /// `false` si macOS no deja usar el atajo.
    func start(_ new: SwitchShortcut) -> Bool {
        guard new != shortcut else { return true }
        stop()
        installHandler()
        guard register(new, .nextWindow), register(new, .previousWindow) else {
            stop()
            return false
        }
        shortcut = new
        // Mientras se elegía el atajo también estaba apagado.
        if new.replacesSystem { SystemSwitcher.setEnabled(false) } else { SystemSwitcher.recover() }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.noteFront() } })
        }
        noteFront()
        warmUp()
        return true
    }

    func stop() {
        end()
        model.pictures = [:]
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        noting?.cancel()
        warming?.cancel()
        if shortcut?.replacesSystem == true { SystemSwitcher.setEnabled(true) }
        shortcut = nil
    }

    private func register(_ shortcut: SwitchShortcut, _ key: GlobalShortcut.Use) -> Bool {
        guard let reference = hotKey(shortcut.keyCode, shortcut.carbonModifiers | (key == .previousWindow ? shiftKey : 0), key) else { return false }
        hotKeys.append(reference)
        return true
    }
    private func hotKey(_ code: UInt16, _ modifiers: Int, _ key: GlobalShortcut.Use) -> EventHotKeyRef? {
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x4252_5341, id: key.rawValue)
        return RegisterEventHotKey(UInt32(code), UInt32(modifiers), id, GetEventDispatcherTarget(), 0, &reference) == noErr ? reference : nil
    }

    private func installHandler() {
        guard handler == nil else { return }
        let types = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        // Vive tanto como la app: `Utilities` es única y no lo suelta.
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, info in
            var id = EventHotKeyID()
            guard let event, let info, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                                         MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr, let key = GlobalShortcut.Use(rawValue: id.id) else { return OSStatus(eventNotHandledErr) }
            let isDown = GetEventKind(event) == UInt32(kEventHotKeyPressed), address = UInt(bitPattern: info)
            return MainActor.assumeIsolated {
                let switcher = Unmanaged<WindowSwitcher>.fromOpaque(UnsafeRawPointer(bitPattern: address)!).takeUnretainedValue()
                switch key {
                case .cancelWindow: if isDown { switcher.end() }
                case .nextWindow, .previousWindow: if isDown { switcher.pressed(key == .nextWindow ? 1 : -1) } else { switcher.stopRepeating() }
                default: return OSStatus(eventNotHandledErr)
                }
                return noErr
            }
        }, types.count, types, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Apunta la ventana que se acaba de usar. Espera a que macOS termine de ponerla delante.
    private func noteFront() {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        // Al cambiar de escritorio llegan dos avisos seguidos: basta con el último.
        noting?.cancel()
        noting = Task { [weak self] in
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
            let id = await Task.detached { WindowServer.front(of: pid) }.value
            if let id, let self, session == nil, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { recent.used(id) }
        }
    }

    // MARK: Con la tecla mantenida

    private var lastStep = 0

    /// Desde un borde del trackpad: cada paso avanza una ventana, y al levantar el dedo se va a la elegida. No necesita el atajo.
    func slide(_ step: Int, isFirst: Bool) {
        if isFirst {
            end()
            begin(isSlide: true)
        }
        // Se pudo cancelar con Esc sin levantar el dedo.
        guard session?.isSlide == true else { return }
        lastStep = step
        if session?.isLoaded == true { move(step) } else { session?.pending += step }
    }
    /// El último paso fue al levantar el dedo, sin querer.
    func takeBackStep() {
        guard session?.isSlide == true else { return }
        if session?.isLoaded == true { move(-lastStep) } else { session?.pending -= lastStep }
    }
    func endSlide() {
        guard session?.isSlide == true else { return }
        if session?.isLoaded == true { commit() } else { session?.isReleased = true }
    }

    private func pressed(_ step: Int) {
        if session == nil { begin() }
        guard session?.isLoaded == true else {
            session?.pending += step
            return repeatWhileHeld(step)
        }
        move(step)
        repeatWhileHeld(step)
    }

    private func begin(isSlide: Bool = false) {
        let new = Session(pending: 0, isSlide: isSlide)
        session = new
        if !isSlide {
            watchRelease()
            // Con Mayúsculas, si se iba hacia atrás.
            if let held = shortcut?.carbonModifiers { cancelKeys = [held, held | shiftKey].compactMap { hotKey(UInt16(kVK_Escape), $0, .cancelWindow) } }
        }
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let apps = Dictionary(running.map { ($0.processIdentifier, $0.localizedName ?? "") }) { first, _ in first }
        let own = NSApp.windows.filter { $0.canBecomeMain && $0.isMiniaturized }
            .map { WindowItem(id: CGWindowID($0.windowNumber), pid: getpid(), title: $0.title, size: $0.frame.size, isMinimized: true) }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        Task {
            for await list in WindowServer.windows(of: apps, ownMinimized: own) {
                guard session?.id == new.id else { return }
                if session?.isLoaded == true { completed(list) } else { loaded(list, front: front) }
            }
        }
    }

    private func ordered(_ list: WindowServer.Listing) -> [WindowItem] {
        let byID = Dictionary((list.visible + list.others).map { ($0.id, $0) }) { first, _ in first }
        return recent.order(visible: list.visible.map(\.id), others: list.others.map(\.id), isPartial: list.isPartial).compactMap { byID[$0] }
    }

    /// Ya ha contestado la app que faltaba. Con el panel a la vista, nada cambia de sitio bajo la mano.
    private func completed(_ list: WindowServer.Listing) {
        var items = ordered(list)
        let old = model.items.map(\.id), chosen = model.items.indices.contains(model.index) ? old[model.index] : nil
        if panel != nil {
            let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
            items = RecentWindows.completed(old, with: items.map(\.id)).compactMap { byID[$0] }
        }
        guard !items.isEmpty else { return end() }
        let index = panel == nil ? model.index : items.firstIndex { $0.id == chosen } ?? model.index
        guard items.map(\.id) != old else { return }
        (model.items, model.index) = (items, min(index, items.count - 1))
        guard let screen = panel?.screen else { return }
        loadIcons()
        arrange(on: screen)
        place(on: screen)
        loadPictures(of: items.map(\.id).filter { !old.contains($0) }, scale: screen.backingScaleFactor)
    }

    private func loaded(_ list: WindowServer.Listing, front: pid_t?) {
        model.items = ordered(list)
        // A medias y vacía: las que falten pueden ser las únicas.
        if model.items.isEmpty && list.isPartial { return }
        guard let first = model.items.first, let session else { return end() }
        self.session?.isLoaded = true
        // Si la app de delante no tiene ventanas, la primera de la lista ya es otra: se empieza en ella.
        let start = first.pid == front || session.pending < 0 ? 0 : -1
        model.index = wrapped(start + session.pending)
        if session.isReleased { return commit() }
        let wait = Self.showDelay - Date.now.timeIntervalSince(session.start)
        Task {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if self.session?.id == session.id { show() }
        }
    }

    private func wrapped(_ index: Int) -> Int {
        let count = model.items.count
        return count == 0 ? 0 : (index % count + count) % count
    }

    private func move(_ step: Int) { select(wrapped(model.index + step)) }

    private func select(_ index: Int) {
        guard model.items.indices.contains(index), index != model.index else { return }
        model.index = index
        announce()
    }

    /// macOS avisa al soltar la tecla: con el panel delante, a Brisa; antes, a la app que lo esté.
    private func watchRelease() {
        let changed: @Sendable () -> Void = { [weak self] in MainActor.assumeIsolated { self?.checkRelease() } }
        releaseMonitors = [NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { _ in changed() },
                           NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { changed(); return $0 }].compactMap { $0 }
        // Al escribir una contraseña macOS no avisa, y se pudo soltar antes de llegar aquí.
        watch = timer(every: 0.1, after: 0.02) { [weak self] in self?.checkRelease() }
    }

    private func checkRelease() {
        guard let shortcut, session != nil else { return end() }
        let flags = NSEvent.ModifierFlags(rawValue: UInt(CGEventSource.flagsState(.combinedSessionState).rawValue))
        guard !flags.isSuperset(of: shortcut.modifiers) else { return }
        if session?.isLoaded == true { commit() } else { session?.isReleased = true }
    }

    /// macOS avisa una vez aunque la tecla siga pulsada: se repite aquí, al ritmo elegido en Ajustes del Sistema.
    private func repeatWhileHeld(_ step: Int) {
        stopRepeating()
        let delay = max(NSEvent.keyRepeatDelay, 0.25), interval = max(NSEvent.keyRepeatInterval, 0.07)
        repeating = timer(every: interval, after: delay) { [weak self] in if self?.panel?.isVisible == true { self?.move(step) } }
    }

    private func stopRepeating() {
        repeating?.invalidate()
        repeating = nil
    }

    private func timer(every interval: TimeInterval, after delay: TimeInterval? = nil, _ action: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(fire: .now + (delay ?? interval), interval: interval, repeats: true) { _ in MainActor.assumeIsolated(action) }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private func commit() {
        let item = model.items.indices.contains(model.index) ? model.items[model.index] : nil
        end()
        guard var item else { return }
        recent.used(item.id)
        if item.pid == getpid() {
            // También la saca del Dock. No basta para pasar delante de otra app: `NSApp.activate()` solo lo pide, y macOS puede no hacerlo.
            NSApp.windows.first { $0.windowNumber == Int(item.id) }?.makeKeyAndOrderFront(nil)
            item.isMinimized = false
        } else { NSRunningApplication(processIdentifier: item.pid)?.unhide() }
        // Un salto anterior a medias ya no cuenta.
        focusing?.cancel()
        focusing = Task.detached(priority: .userInitiated) { [item] in WindowServer.focus(item) }
    }

    /// Cierra el panel sin cambiar de ventana y lo suelta. Solo quedan las imágenes de las ventanas más recientes.
    private func end() {
        session = nil
        cancelKeys.forEach { UnregisterEventHotKey($0) }
        cancelKeys = []
        watch?.invalidate()
        watch = nil
        releaseMonitors.forEach(NSEvent.removeMonitor)
        releaseMonitors = []
        stopRepeating()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        if !model.items.isEmpty {
            let kept = SavedPictures.kept(of: model.items.map(\.id))
            model.pictures = model.pictures.filter { kept.contains($0.key) }
        }
        (model.items, model.icons) = ([], [:])
    }

    // MARK: Panel

    private func show() {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let panel = makePanel()
        self.panel = panel
        loadIcons()
        arrange(on: screen)
        panel.contentView = content(model)
        place(on: screen)
        panel.makeKeyAndOrderFront(nil)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let code = Int(event.keyCode)
            MainActor.assumeIsolated { self?.key(code) }
            // Con ⌘ pulsada, ⌘ Q saldría de Brisa: ninguna tecla pasa de aquí.
            return nil
        }
        announce()
        loadPictures(of: model.items.map(\.id), scale: screen.backingScaleFactor)
    }

    private func content(_ model: Model) -> NSView {
        NSHostingView(rootView: SwitcherView(model: model, hover: { [weak self] in self?.hovered($0) },
                                             choose: { [weak self] in self?.chosen($0) }, close: { [weak self] in self?.close($0) }).themed())
    }

    private func loadIcons() {
        for pid in Set(model.items.map(\.pid)) where model.icons[pid] == nil { model.icons[pid] = NSRunningApplication(processIdentifier: pid)?.icon }
    }

    /// El primer panel tarda mucho más que los demás: se dibuja uno de muestra, que no llega a verse, al poco de encenderlo.
    private func warmUp() {
        guard !isWarm else { return }
        warming = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(2))) != nil, let self, session == nil else { return }
            isWarm = true
            let sample = Model(), panel = makePanel()
            sample.items = [WindowItem(id: 0, pid: getpid(), title: "Brisa", size: CGSize(width: 800, height: 600))]
            sample.icons[getpid()] = NSRunningApplication.current.icon
            sample.grid = SwitcherGrid(shapes: [4 / 3], width: 800, height: 600)
            let view = content(sample)
            panel.contentView = view
            panel.setContentSize(view.fittingSize)
            if let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) { view.cacheDisplay(in: view.bounds, to: image) }
            panel.contentView = nil
        }
    }

    private func makePanel() -> NSPanel {
        let panel = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, true)
        (panel.isReleasedWhenClosed, panel.hidesOnDeactivate, panel.animationBehavior) = (false, false, .none)
        return panel
    }

    private func arrange(on screen: NSScreen) {
        let area = screen.visibleFrame.size, margin = 2 * SwitcherView.margin
        model.grid = SwitcherGrid(shapes: model.items.map { $0.size.width / max($0.size.height, 1) }, width: area.width * 0.9 - margin, height: area.height * 0.85 - margin)
    }

    private func place(on screen: NSScreen) {
        guard let panel, let content = panel.contentView else { return }
        let size = content.fittingSize, area = screen.visibleFrame
        panel.setFrame(NSRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(), width: size.width, height: size.height), display: true)
    }

    /// El panel sale con las imágenes de la última vez, o con el icono si no hay, y aquí se piden las de ahora.
    private func loadPictures(of windows: [CGWindowID], scale: Double) {
        guard CGPreflightScreenCaptureAccess(), let id = session?.id else { return model.pictures = [:] }
        let height = model.grid.height * scale
        var waiting = SavedPictures.loadOrder(windows, saved: Set(model.pictures.keys)).makeIterator()
        Task {
            await withTaskGroup(of: (CGWindowID, CGImage?).self) { group in
                func next() {
                    guard let window = waiting.next() else { return }
                    group.addTask(priority: .userInitiated) { (window, WindowServer.picture(of: window, height: height)) }
                }
                for _ in 0..<SavedPictures.atOnce { next() }
                for await (window, image) in group {
                    guard session?.id == id else { return group.cancelAll() }
                    // Se pudo cerrar mientras tanto. Si no llega la nueva, vale la que había.
                    if let image, model.items.contains(where: { $0.id == window }) { model.pictures[window] = image }
                    next()
                }
            }
        }
    }

    private func key(_ code: Int) {
        switch code {
        case kVK_Escape: end()
        case kVK_LeftArrow: move(-1)
        case kVK_RightArrow: move(1)
        case kVK_UpArrow: select(model.grid.vertical(from: model.index, down: false))
        case kVK_DownArrow: select(model.grid.vertical(from: model.index, down: true))
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space: commit()
        case kVK_Delete, kVK_ForwardDelete: close(model.index)
        default: break
        }
    }

    private func hovered(_ index: Int) {
        if let session, session.pointer != NSEvent.mouseLocation { select(index) }
    }

    private func chosen(_ index: Int) {
        guard model.items.indices.contains(index) else { return }
        model.index = index
        commit()
    }

    private func close(_ index: Int) {
        guard model.items.indices.contains(index), let id = session?.id else { return }
        let item = model.items[index]
        Task {
            if item.pid == getpid() { NSApp.windows.first { $0.windowNumber == Int(item.id) }?.performClose(nil) } else {
                guard await Task.detached(operation: { WindowServer.close(item) }).value else { return NSSound.beep() }
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard session?.id == id, let now = model.items.firstIndex(of: item) else { return }
            // La app pregunta algo antes de cerrar: se va a esa ventana para poder contestar.
            if await Task.detached(operation: { WindowServer.exists(item) }).value { return chosen(now) }
            model.items.remove(at: now)
            model.pictures[item.id] = nil
            guard !model.items.isEmpty else { return end() }
            model.index = min(model.index > now ? model.index - 1 : model.index, model.items.count - 1)
            guard let screen = panel?.screen else { return }
            arrange(on: screen)
            place(on: screen)
        }
    }

    /// VoiceOver no sigue la selección de un panel sin foco propio.
    private func announce() {
        guard let panel, panel.isVisible, model.items.indices.contains(model.index) else { return }
        NSAccessibility.post(element: panel, notification: .announcementRequested,
                             userInfo: [.announcement: model.items[model.index].title, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    private final class KeyPanel: NSPanel {
        override var canBecomeKey: Bool { true }
    }
}

/// El ⌘ Tab de macOS. Apagarlo dura hasta cerrar la sesión, aunque Brisa se cierre: hay que acordarse de devolverlo.
@MainActor enum SystemSwitcher {
    private typealias SetHotKey = @convention(c) (Int32, Bool) -> CGError
    private static let setHotKey: SetHotKey? = Spaces.symbol("CGSSetSymbolicHotKeyEnabled")
    private static let key = "tookSystemSwitcher"

    static func setEnabled(_ isEnabled: Bool) {
        UserDefaults.standard.set(!isEnabled, forKey: key)
        // ⌘ Tab y ⇧ ⌘ Tab.
        for hotKey: Int32 in [1, 2] { _ = setHotKey?(hotKey, isEnabled) }
    }

    /// Por si la última vez Brisa terminó de golpe.
    static func recover() { if UserDefaults.standard.bool(forKey: key) { setEnabled(true) } }
}

struct SwitcherView: View {
    static let margin = 12.0
    @Environment(\.theme) private var theme
    let model: WindowSwitcher.Model
    let hover: (Int) -> Void
    let choose: (Int) -> Void
    let close: (Int) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(spacing: SwitcherGrid.spacing) {
            ForEach(model.grid.rows, id: \.self) { row in
                HStack(spacing: SwitcherGrid.spacing) { ForEach(row, id: \.self) { index in if model.items.indices.contains(index) { cell(index) } } }
            }
        }
        .padding(Self.margin).background(theme.card, in: shape).contrastBorder(shape).environment(\.isOnCard, true).fixedSize()
    }

    private func cell(_ index: Int) -> some View {
        let item = model.items[index], width = model.grid.widths[index], height = model.grid.height, isChosen = index == model.index
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                icon(item, 16)
                Text(item.title).font(.system(size: 12, weight: isChosen ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
                if isChosen {
                    Button("Cerrar ventana", systemImage: "xmark") { close(index) }
                        .labelStyle(.iconOnly).font(.system(size: 9, weight: .bold)).frame(width: 18, height: 18)
                        // Se pulsa en 24 aunque se vea en 18: alrededor, un clic cambia de ventana.
                        .contentShape(Rectangle().inset(by: -3)).buttonStyle(.plain).help("Cerrar ventana")
                }
            }
            .frame(width: width, height: SwitcherGrid.header - 6).padding(.bottom, 6)
            ZStack {
                if let picture = model.pictures[item.id] {
                    Image(decorative: picture, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit).clipShape(.rect(cornerRadius: 6, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.chip)
                    icon(item, min(64, height * 0.45))
                }
            }
            .frame(width: width, height: height)
        }
        .padding(SwitcherGrid.padding)
        .background(isChosen ? theme.glow : .clear, in: shape)
        .overlay { if isChosen { shape.strokeBorder(theme.accent, lineWidth: 3) } }
        .contentShape(.rect)
        .onContinuousHover { if case .active = $0 { hover(index) } }
        .onTapGesture { choose(index) }
        .accessibilityElement(children: .combine).accessibilityLabel(item.title).accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func icon(_ item: WindowItem, _ size: Double) -> some View {
        if let image = model.icons[item.pid] { Image(nsImage: image).resizable().frame(width: size, height: size).accessibilityHidden(true) }
    }
}

/// Botón que enseña el atajo; al pulsarlo, escucha el siguiente.
struct ShortcutField: View {
    @Environment(Utilities.self) private var utilities
    @State private var monitor: Any?
    @State private var problem: SwitchShortcut.Problem?
    @Binding var shortcut: SwitchShortcut?
    /// Al que se vuelve; nulo si se puede quedar sin ninguno.
    var usual: SwitchShortcut?
    /// Los que ya usa Brisa para otra cosa.
    let others: [SwitchShortcut?]

    private var isHeld: Bool { usual != nil }

    var body: some View {
        let title = isHeld ? String(localized: "Atajo") : String(localized: "Atajo de teclado")
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title).accessibilityHidden(true)
                Button(monitor != nil ? String(localized: "Pulsa el atajo…") : shortcut?.title ?? String(localized: "Elegir…")) { if monitor == nil { listen() } else { finish() } }
                    .buttonStyle(.pill).accessibilityLabel(title).accessibilityValue(shortcut?.title ?? String(localized: "Ninguno"))
            }
            // Debajo: en la columna no caben los dos.
            if monitor != nil { Text("Esc para dejarlo como está").foregroundStyle(Palette.muted) } else if shortcut != usual {
                Button(isHeld ? String(localized: "Volver a ⌘ Tab") : String(localized: "Quitar atajo")) { (shortcut, problem) = (usual, nil) }.buttonStyle(.pill)
            }
            if let problem { Text(text(problem)).foregroundStyle(Palette.danger).fixedSize(horizontal: false, vertical: true) }
        }
        .onDisappear(perform: finish)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in finish() }
    }

    private func listen() {
        problem = nil
        utilities.isChoosingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let code = event.keyCode, flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask), character = event.charactersIgnoringModifiers ?? ""
            MainActor.assumeIsolated { pressed(code, flags, character) }
            return nil
        }
    }

    private func pressed(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ character: String) {
        if Int(code) == kVK_Escape && flags.isDisjoint(with: SwitchShortcut.holdable) { return finish() }
        let new = SwitchShortcut(keyCode: code, modifiers: flags, character: character)
        problem = SwitchShortcut.problem(modifiers: flags, character: character, isHeld: isHeld, isTaken: others.contains(new) || new.isTakenBySystem || !isHeld && new.replacesSystem)
        guard problem == nil else { return }
        shortcut = new
        finish()
    }

    private func finish() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        utilities.isChoosingShortcut = false
    }

    private func text(_ problem: SwitchShortcut.Problem) -> String {
        switch problem {
        case .needsModifier: isHeld ? String(localized: "Añade ⌘, ⌥ o ⌃: es la tecla que se mantiene mientras eliges.") : String(localized: "Añade dos de estas: ⌘, ⌥ o ⌃.")
        case .usesShift: isHeld ? String(localized: "Sin Mayúsculas: sirve para ir hacia atrás.") : String(localized: "Sin Mayúsculas: usa ⌘, ⌥ o ⌃.")
        case .usedByApps: String(localized: "Con ⌘ sola, esa tecla es de las apps, como ⌘C para copiar. Añade ⌥ o ⌃.")
        case .needsTwo: String(localized: "Con una sola, esa tecla ya sirve para escribir o para otras apps. Añade otra: ⌘, ⌥ o ⌃.")
        case .taken: String(localized: "macOS o Brisa ya usan ese atajo. Prueba con otro.")
        }
    }
}
