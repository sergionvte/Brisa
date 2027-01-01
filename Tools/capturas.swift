import SwiftUI
let out = CommandLine.arguments[1], lang = CommandLine.arguments[2]
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
@MainActor func save(_ v: NSView, _ name: String) { let b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: b); try! b.representation(using: .png, properties: [:])!.write(to: URL(filePath: out + "/" + name + ".png")) }
Task { @MainActor in
    let d = UserDefaults.standard; d.set(true, forKey: "welcomed"); d.set("home", forKey: "section"); d.set(["awake", "edges", "windows", "notes", "pocket", "clipboard", "gestures", "keyboard"], forKey: "menuTools")
    let model = AppModel.shared, monitor = Monitor.shared, es = lang == "es"
    func item(_ n: String, _ b: Int64, _ c: CleanupCategory, _ think: Bool = false) -> CleanupItem { CleanupItem(name: n, detail: "", bytes: b, category: c, target: .file(URL(filePath: "/prueba/\(n)")), blockedReason: nil, needsThought: think) }
    @MainActor func fill() {
        model.items = [item("a", 1_800_000_000, .caches), item("b", 1_340_000_000, .xcode), item("c", 86_000_000, .logs), item("d", 11_470_000_000, .orphans)]
        model.hasScanned = true; model.hasFullDiskAccess = true; model.isWorking = false
        monitor.memory = MemorySnapshot(total: 16_000_000_000, app: 7_000_000_000, wired: 2_500_000_000, compressed: 1_000_000_000); monitor.pressure = .normal; monitor.disk = DiskSnapshot(total: 494_000_000_000, free: 83_600_000_000); monitor.cpu = 0.08
    }
    fill()
    for look in ["dark", "light"] {
        app.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua)
        for theme in Theme.allCases {
            d.set(theme.rawValue, forKey: "theme")
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.backgroundColor = NSColor(theme.ground)
            w.contentViewController = NSHostingController(rootView: RootView().environment(model).environment(monitor).environment(Utilities.shared).themed())
            w.setFrame(NSRect(x: 0, y: 0, width: 1000, height: 720), display: true); w.orderBack(nil)
            let p = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 524), styleMask: [.borderless], backing: .buffered, defer: false)
            p.isReleasedWhenClosed = false
            p.contentView = NSHostingView(rootView: MenuBarView().environment(model).environment(monitor).environment(Utilities.shared).themed()); p.orderBack(nil)
            try? await Task.sleep(for: .milliseconds(900)); fill(); try? await Task.sleep(for: .milliseconds(900))
            save(w.contentView!.superview!, "home-\(lang)-\(theme.rawValue)-\(look)"); save(p.contentView!, "menu-\(lang)-\(theme.rawValue)-\(look)")
            w.orderOut(nil); p.orderOut(nil)
        }
    }
    exit(0)
}
app.run()
