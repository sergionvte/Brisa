import AppKit
import Observation

/// Esconde iconos de la barra de menús y pone una flecha para sacarlos. Con los iconos escondidos no hay nada en marcha, salvo la vigilancia del aviso de privacidad.
@MainActor @Observable
final class MenuBarIcons: NSObject {
    static let shared = MenuBarIcons()

    enum Delay: Int, CaseIterable {
        case five = 5, ten = 10, thirty = 30, never = 0
        var title: String {
            switch self {
            case .five: String(localized: "5 s")
            case .ten: String(localized: "10 s")
            case .thirty: String(localized: "30 s")
            case .never: String(localized: "Nunca")
            }
        }
    }
    enum Problem { case noAccess, failed }
    struct App: Identifiable { let id: String, name: String, path: String?, isOpen: Bool }

    private(set) var isOn = false
    private(set) var isHiding = false
    private(set) var problem: Problem?
    /// Las que tienen icono en la barra, con las abiertas primero.
    private(set) var apps: [App] = []
    private(set) var chosen: Set<String>
    private(set) var chosenSystem: Set<SystemIcon>
    /// El aviso de que una app controla a otras. Es de privacidad: solo si se pide.
    private(set) var hidesNotice: Bool
    var count: Int { chosen.count + chosenSystem.count + (hidesNotice ? 1 : 0) }
    var delay: Delay {
        didSet {
            defaults.set(delay.rawValue, forKey: "menuBarDelay")
            if isOn && !isHiding { hideLater() }
        }
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let hider = MenuBarHider(store: .system, defaults: .standard)
    @ObservationIgnored private let system = SystemIconHider(store: .system, defaults: .standard)
    /// La carpeta de macOS que se eligió; mientras esté aquí, Brisa puede usarla.
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var arrow: NSStatusItem?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private let notice = OverrideNotice()
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    /// Desde cuándo están a la vista.
    @ObservationIgnored private var shownAt: ContinuousClock.Instant?
    @ObservationIgnored private var turning: Task<Void, Never>?
    /// Grados que lleva girada la flecha: 0 apunta a los escondidos, 180 a guardarlos.
    @ObservationIgnored private var angle = 0.0

    private override init() {
        chosen = Set(defaults.stringArray(forKey: "menuBarChosen") ?? [])
        chosenSystem = Set((defaults.stringArray(forKey: "menuBarSystemChosen") ?? []).compactMap(SystemIcon.init))
        hidesNotice = defaults.bool(forKey: "menuBarNotice")
        delay = Delay(rawValue: defaults.object(forKey: "menuBarDelay") as? Int ?? Delay.ten.rawValue) ?? .ten
        super.init()
    }

    /// Al abrir Brisa. Si la última vez se cerró de golpe, aquí vuelve lo que quedó escondido.
    func launch() {
        let wasOn = defaults.bool(forKey: "menuBarIcons")
        guard wasOn || !hider.owned.isEmpty || !hider.added.isEmpty || !system.owned.isEmpty else { return }
        if !wasOn { try? system.restore() }
        guard openFolder() else {
            try? system.restore()
            (isOn, problem) = (wasOn, .noAccess)
            return
        }
        if wasOn { start() } else { attempt(bringBack) }
    }

    func turn(_ on: Bool) {
        guard on != isOn else { return }
        if on {
            guard openFolder() || askForFolder() else { return }
            start()
        } else {
            timer?.cancel()
            noticeTask?.cancel()
            notice.stop()
            let isBack = (try? system.restore()) != nil
            attempt(bringBack)
            if !isBack && problem == nil { problem = .failed }
            // Si no se pudieron devolver, sigue encendida y con su aviso: apagada parecería que ya están.
            guard isBack && (hider.owned.isEmpty || problem == .noAccess) else { return }
            (isOn, isHiding, problem) = (false, false, nil)
            updateArrow()
        }
        defaults.set(isOn, forKey: "menuBarIcons")
    }

    /// Al salir de Brisa vuelven todos.
    func stop() {
        timer?.cancel()
        noticeTask?.cancel()
        notice.stop()
        try? system.restore()
        guard folder != nil else { return }
        try? bringBack()
    }

    func toggle(_ id: String) {
        if chosen.remove(id) == nil { chosen.insert(id) }
        defaults.set(chosen.sorted(), forKey: "menuBarChosen")
        hide()
    }

    func toggle(_ icon: SystemIcon) {
        if chosenSystem.remove(icon) == nil { chosenSystem.insert(icon) }
        defaults.set(chosenSystem.map(\.rawValue).sorted(), forKey: "menuBarSystemChosen")
        hide()
    }

    func toggleNotice() {
        hidesNotice.toggle()
        defaults.set(hidesNotice, forKey: "menuBarNotice")
        noticeTask?.cancel()
        hide()
        if !hidesNotice { attempt(hider.removeAdded) }
        watchNotice()
    }

    /// La falta de permiso o un fallo, otra vez.
    func retry() {
        if folder == nil { guard openFolder() || askForFolder() else { return } }
        start()
    }

    func refresh() {
        guard isOn, folder != nil, let states = try? hider.states() else { return }
        let open = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)), owned = hider.owned
        apps = states.compactMap { id, isAllowed -> App? in
            // Las apagadas en Ajustes del Sistema ya no salen: no hay nada que esconder.
            guard id != Bundle.main.bundleIdentifier, id != OverrideNotice.id, isAllowed || owned.contains(id) || chosen.contains(id) else { return nil }
            let path = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path
            // macOS recuerda también programas internos y apps que ya no están.
            guard chosen.contains(id) || path.map({ open.contains(id) || $0.contains("/Applications/") }) == true else { return nil }
            let name = path.map { FileManager.default.displayName(atPath: $0).replacing(/\.app$/, with: "") } ?? id
            return App(id: id, name: name, path: path, isOpen: open.contains(id))
        }
        .sorted { $0.isOpen != $1.isOpen ? $0.isOpen : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Esconder y sacar

    private func start() {
        isOn = true
        hide()
        if !hidesNotice { attempt(hider.removeAdded) }
        watchNotice()
        refresh()
    }

    private func hide() {
        timer?.cancel()
        attempt {
            try system.hide(chosenSystem)
            // El aviso, si ya está apagado, se queda así; si lleva un rato encendido, se va con los demás; si no, va aparte.
            try hider.hide(isNoticeOff || isNoticeReady ? chosen.union([OverrideNotice.id]) : chosen)
        }
        shownAt = nil
        isHiding = problem == nil && count > 0
        if hidesNotice && !isNoticeOff { hideNotice() }
        updateArrow()
    }

    private func show() {
        noticeTask?.cancel()
        let before = Self.windows(of: owners)
        attempt {
            try system.show()
            try hider.show()
        }
        shownAt = .now
        isHiding = problem != nil && !hider.owned.isEmpty
        updateArrow()
        hideLater(ignoring: before)
    }

    private var isNoticeOff: Bool { hidesNotice && hider.owned.contains(OverrideNotice.id) }

    /// Ya encendido y visto por macOS: se puede apagar sin esperar.
    private var isNoticeReady: Bool {
        guard hidesNotice, let shownAt, shownAt.duration(to: .now) > .milliseconds(350) else { return false }
        return (try? hider.states()[OverrideNotice.id]) == true
    }

    /// macOS solo obedece al pasar de encendido a apagado, y necesita un momento entre los dos.
    private func hideNotice() {
        noticeTask?.cancel()
        guard isHiding, folder != nil else { return }
        noticeTask = Task { [hider, chosen] in
            do {
                try hider.hide(chosen)
                try hider.add(OverrideNotice.id)
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { try hider.hide(chosen.union([OverrideNotice.id])) }
            } catch { problem = .failed }
        }
    }

    private func watchNotice() {
        guard isOn, hidesNotice, folder != nil else { return notice.stop() }
        notice.start { [weak self] in
            guard let self, isHiding else { return false }
            hideNotice()
            return true
        }
    }

    private func bringBack() throws {
        try hider.show()
        try hider.removeAdded()
    }

    /// Se vuelven a esconder solos, salvo que se esté usando alguno.
    private func hideLater(ignoring before: Set<Int> = []) {
        timer?.cancel()
        guard delay != .never, count > 0 else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.delay.rawValue ?? 0), tolerance: .milliseconds(500))
            while !Task.isCancelled, self?.isInUse(ignoring: before) == true { try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500)) }
            if !Task.isCancelled { self?.hide() }
        }
    }

    /// El puntero en la barra, o el menú o la ventana de uno de ellos abiertos.
    private func isInUse(ignoring before: Set<Int>) -> Bool {
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }), pointer.y >= screen.visibleFrame.maxY, screen.visibleFrame.maxY < screen.frame.maxY { return true }
        return !Self.windows(of: owners).subtracting(before).isEmpty
    }

    /// Las apps de esos iconos; los paneles de los de Apple son del Centro de control.
    private var owners: Set<String> {
        chosen.union(chosenSystem.isEmpty ? [] : ["com.apple.controlcenter"]).union(hidesNotice ? [OverrideNotice.id] : [])
    }

    /// Las que esas apps enseñan por encima de lo normal, como hacen los menús y los paneles de la barra.
    private static func windows(of ids: Set<String>) -> Set<Int> {
        let owners = Set(NSWorkspace.shared.runningApplications.filter { ids.contains($0.bundleIdentifier ?? "") }.map { Int($0.processIdentifier) })
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return Set(all.compactMap { window in
            guard let owner = window[kCGWindowOwnerPID as String] as? Int, owners.contains(owner), (window[kCGWindowLayer as String] as? Int ?? 0) > 0 else { return nil }
            // Las que no pasan del alto de la barra son los propios iconos.
            guard let bounds = window[kCGWindowBounds as String] as? [String: Any], (bounds["Height"] as? Double ?? 0) > 44 else { return nil }
            return window[kCGWindowNumber as String] as? Int
        })
    }

    private func attempt(_ change: () throws -> Void) {
        guard folder != nil else { return problem = .noAccess }
        do {
            try change()
            problem = nil
        } catch { problem = .failed }
    }

    // MARK: La flecha

    private func updateArrow() {
        guard isOn, count > 0 else {
            turning?.cancel()
            arrow.map(NSStatusBar.system.removeStatusItem)
            arrow = nil
            return
        }
        let isNew = arrow == nil
        if isNew {
            let new = NSStatusBar.system.statusItem(withLength: 20)
            new.autosaveName = "flecha"
            new.button?.target = self
            new.button?.action = #selector(clicked)
            new.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            arrow = new
        }
        let text = isHiding ? String(localized: "Mostrar los iconos escondidos") : String(localized: "Esconder los iconos")
        arrow?.button?.setAccessibilityLabel(text)
        arrow?.button?.toolTip = text
        turnArrow(to: isHiding ? 0 : 180, animated: !isNew)
    }

    /// Gira mientras los iconos salen o se guardan. La barra enseña una copia del botón, así que se le da la imagen de cada paso.
    private func turnArrow(to goal: Double, animated: Bool) {
        turning?.cancel()
        let from = angle
        guard animated, from != goal, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return drawArrow(goal) }
        turning = Task { [weak self] in
            let start = ContinuousClock.now
            while !Task.isCancelled {
                let done = min(start.duration(to: .now) / .milliseconds(320), 1), left = 1 - done
                self?.drawArrow(from + (goal - from) * (1 - left * left * left))
                guard done < 1 else { return }
                try? await Task.sleep(for: .milliseconds(16), tolerance: .zero)
            }
        }
    }

    private static let chevron = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
    private func drawArrow(_ angle: Double) {
        self.angle = angle
        guard let chevron = Self.chevron else { return }
        let side = 16.0, size = chevron.size
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            let turn = NSAffineTransform()
            turn.translateX(by: side / 2, yBy: side / 2)
            turn.rotate(byDegrees: angle)
            turn.concat()
            chevron.draw(in: NSRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
            return true
        }
        image.isTemplate = true
        arrow?.button?.image = image
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp { AppDelegate.open(.tools, .menuBar) } else if isHiding { show() } else { hide() }
    }

    // MARK: El permiso

    /// La que se eligió otra vez; macOS la recuerda entre arranques.
    private func openFolder() -> Bool {
        if folder != nil { return true }
        var isStale = false
        guard let mark = defaults.data(forKey: "menuBarFolder"),
              let url = try? URL(resolvingBookmarkData: mark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale) else { return false }
        return use(url, saving: isStale)
    }

    private func askForFolder() -> Bool {
        let panel = NSOpenPanel()
        panel.message = String(localized: "macOS guarda en esta carpeta qué iconos salen en la barra de menús. Pulsa «Permitir» para que Brisa pueda esconderlos.")
        panel.prompt = String(localized: "Permitir")
        (panel.canChooseDirectories, panel.canChooseFiles) = (true, false)
        panel.directoryURL = MenuBarStore.folder
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        guard use(url, saving: true) else {
            NSSound.beep()
            return false
        }
        return true
    }

    private func use(_ url: URL, saving: Bool) -> Bool {
        guard url.standardizedFileURL.path == MenuBarStore.folder.standardizedFileURL.path else { return false }
        // Antes de empezar a usarla: la marca lleva dentro el permiso.
        if saving, let mark = try? url.bookmarkData(options: .withSecurityScope) { defaults.set(mark, forKey: "menuBarFolder") }
        guard url.startAccessingSecurityScopedResource() else { return false }
        folder = url
        return true
    }
}
