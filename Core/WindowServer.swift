import AppKit
import ApplicationServices
import Synchronization

struct WindowItem: Identifiable, Equatable, Sendable {
    let id: CGWindowID
    let pid: pid_t
    var title: String
    var size: CGSize
    var isMinimized = false
}

/// Las ventanas de todos los escritorios. Apple no ofrece ni la lista ni cómo saltar a una, así que se pide al servidor de
/// ventanas, como en `Spaces`. Nada de esto se llama desde el hilo principal: una app colgada tarda en contestar.
enum WindowServer {
    struct Listing: Sendable {
        /// Las que están a la vista, de delante atrás.
        var visible: [WindowItem] = []
        var others: [WindowItem] = []
        /// Falta alguna app por contestar: puede haber ventanas minimizadas que aún no se sepan.
        var isPartial = false
    }
    /// Una app que tarda más no retrasa a las demás: la lista sale sin ella y se completa cuando contesta.
    private static let patience = 0.03

    /// `apps` son las que salen en el Dock. Las propias minimizadas las da la interfaz: Brisa no puede preguntarse a sí misma.
    /// Una lista, o dos si alguna app se hace esperar.
    static func windows(of apps: [pid_t: String], ownMinimized: [WindowItem]) -> AsyncStream<Listing> {
        AsyncStream { stream in
            DispatchQueue.global(qos: .userInitiated).async {
                let described = describe(apps), spaces = spaces(), own = getpid()
                let current = inSpaces(spaces.current), elsewhere = inSpaces(spaces.others).subtracting(current), order = onScreen()
                let answers = Answers(), group = DispatchGroup()
                for pid in apps.keys where pid != own {
                    DispatchQueue.global(qos: .userInitiated).async(group: group) {
                        if let found = ask(pid, described) { answers.byApp.withLock { $0[pid] = found } }
                    }
                }
                func listing() -> Listing {
                    arrange(described, known: answers.byApp.withLock { $0 }, order: order, current: current, elsewhere: elsewhere, ownMinimized: ownMinimized, apps: apps)
                }
                if group.wait(timeout: .now() + patience) == .timedOut {
                    var early = listing()
                    early.isPartial = true
                    stream.yield(early)
                    group.wait()
                }
                stream.yield(listing())
                stream.finish()
            }
        }
    }

    private final class Answers: Sendable { let byApp = Mutex<[pid_t: [CGWindowID: WindowItem]]>([:]) }

    /// Las ventanas que la app cuenta como suyas. Nulo si no contesta a tiempo.
    private static func ask(_ pid: pid_t, _ described: [CGWindowID: WindowItem]) -> [CGWindowID: WindowItem]? {
        guard let elements = windowElements(of: pid) else { return nil }
        var found: [CGWindowID: WindowItem] = [:]
        for element in elements {
            guard let id = identifier(of: element), let size = described[id]?.size else { continue }
            // Las dos cosas en una sola pregunta.
            var values: CFArray?
            AXUIElementSetMessagingTimeout(element, 0.2)
            let result = AXUIElementCopyMultipleAttributeValues(element, [kAXTitleAttribute, kAXMinimizedAttribute] as CFArray, [], &values)
            if result == .cannotComplete { return nil }
            let pair = values as? [Any] ?? []
            found[id] = WindowItem(id: id, pid: pid, title: pair.first as? String ?? "", size: size, isMinimized: pair.last as? Bool ?? false)
        }
        return found
    }

    private static func arrange(_ described: [CGWindowID: WindowItem], known: [pid_t: [CGWindowID: WindowItem]], order: [CGWindowID], current: Set<CGWindowID>,
                                elsewhere: Set<CGWindowID>, ownMinimized: [WindowItem], apps: [pid_t: String]) -> Listing {
        func item(_ id: CGWindowID) -> WindowItem? {
            guard var item = described[id] else { return nil }
            if item.title.isEmpty { item.title = known[item.pid]?[id]?.title ?? "" }
            return item
        }

        var result = Listing()
        for id in order where current.contains(id) {
            // Las hojas y los globos también son ventanas, pero la app no las cuenta entre las suyas.
            guard let item = item(id), known[item.pid].map({ $0[id] != nil }) ?? true else { continue }
            result.visible.append(item)
        }
        result.others = elsewhere.sorted(by: >).compactMap(item)
        // Minimizadas o de una app oculta: no están en ningún escritorio y solo las conoce su app.
        let placed = Set(result.visible.map(\.id) + result.others.map(\.id))
        let hidden = known.values.flatMap(\.values).filter { !placed.contains($0.id) && ($0.isMinimized || !current.contains($0.id)) }
        result.others += (hidden + ownMinimized).sorted { $0.id > $1.id }
        for index in result.visible.indices where result.visible[index].title.isEmpty { result.visible[index].title = apps[result.visible[index].pid] ?? "" }
        for index in result.others.indices where result.others[index].title.isEmpty { result.others[index].title = apps[result.others[index].pid] ?? "" }
        return result
    }

    /// La ventana de delante de una app, sin preguntarle a ella.
    static func front(of pid: pid_t) -> CGWindowID? {
        // Solo las que se ven, y ya van de delante atrás: se llama cada vez que se cambia de app.
        list(.optionOnScreenOnly).lazy.compactMap { item($0, apps: [pid: ""])?.id }.first
    }

    /// Sigue abierta, a la vista o no.
    static func exists(_ item: WindowItem) -> Bool {
        windowElements(of: item.pid)?.contains { identifier(of: $0) == item.id } ?? true
    }

    /// Imagen de la ventana aunque esté tapada, minimizada o en otro escritorio. Pide el permiso de grabar la pantalla.
    /// `height` va en píxeles.
    static func picture(of id: CGWindowID, height: Double) -> CGImage? { autoreleasepool { shrunk(id, height) } }

    private static func shrunk(_ id: CGWindowID, _ height: Double) -> CGImage? {
        guard let capture, let connection = Spaces.connection else { return nil }
        var id = id
        // 1 << 11: sin sombra; 1 << 9: a tamaño normal, sin el doble de puntos.
        guard let image = (capture(connection(), &id, 1, 1 << 11 | 1 << 9)?.takeRetainedValue() as? [CGImage])?.first else { return nil }
        // La original ocupa varios megas; se guarda una del tamaño en que se ve.
        let scale = min(1, height / Double(image.height)), width = max(1, Int(Double(image.width) * scale)), tall = max(1, Int(Double(image.height) * scale))
        guard let context = CGContext(data: nil, width: width, height: tall, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: tall))
        return context.makeImage()
    }

    /// Trae la ventana delante; si está en otro escritorio, macOS va hasta él. Primero salta y luego habla con la app: ocupada,
    /// puede tardar en contestar. Si entretanto se elige otra ventana, la tarea se cancela y esta ya no se toca.
    static func focus(_ item: WindowItem) {
        if !item.isMinimized { bring(item) }
        let window = element(of: item)
        guard !Task.isCancelled else { return }
        if item.isMinimized {
            if let window { AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
            bring(item)
        }
        if let window { AXUIElementPerformAction(window, kAXRaiseAction as CFString) }
    }

    private static func bring(_ item: WindowItem) {
        var process = ProcessSerialNumber()
        guard let processForPID, let setFront, processForPID(item.pid, &process) == 0 else {
            NSRunningApplication(processIdentifier: item.pid)?.activate()
            return
        }
        // 0x200: lo ha pedido la persona.
        _ = setFront(&process, item.id, 0x200)
        makeKey(item.id, of: &process)
    }

    /// Pulsa su botón de cerrar: si hay algo sin guardar, la app pregunta como siempre.
    static func close(_ item: WindowItem) -> Bool {
        guard let window = element(of: item), let button = value(window, kAXCloseButtonAttribute) else { return false }
        return AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) == .success
    }

    // MARK: Servidor de ventanas

    private static func describe(_ apps: [pid_t: String]) -> [CGWindowID: WindowItem] {
        list(.optionAll).reduce(into: [:]) { result, window in if let item = item(window, apps: apps) { result[item.id] = item } }
    }

    private static func list(_ option: CGWindowListOption) -> [[CFString: Any]] {
        CGWindowListCopyWindowInfo([option, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
    }

    /// Nulo si no es una ventana normal de una de esas apps.
    private static func item(_ window: [CFString: Any], apps: [pid_t: String]) -> WindowItem? {
        guard window[kCGWindowLayer] as? Int == 0, (window[kCGWindowAlpha] as? Double ?? 0) > 0,
              let pid = window[kCGWindowOwnerPID] as? pid_t, apps[pid] != nil, let id = window[kCGWindowNumber] as? CGWindowID,
              let bounds = window[kCGWindowBounds] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds),
              frame.width >= 60, frame.height >= 60 else { return nil }
        return WindowItem(id: id, pid: pid, title: window[kCGWindowName] as? String ?? "", size: frame.size)
    }

    /// De delante atrás.
    private static func onScreen() -> [CGWindowID] {
        list(.optionOnScreenOnly).compactMap { $0[kCGWindowNumber] as? CGWindowID }
    }

    /// El escritorio que se ve en cada pantalla, y los demás.
    private static func spaces() -> (current: [Int], others: [Int]) {
        let displays = Spaces.displays()
        let current = displays.compactMap { ($0["Current Space"] as? [String: Any])?["id64"] as? Int }
        let all = displays.flatMap { ($0["Spaces"] as? [[String: Any]] ?? []).compactMap { $0["id64"] as? Int } }
        return (current, all.filter { !current.contains($0) })
    }

    /// Solo las que se ven en esos escritorios: las apps guardan además ventanas ocultas que no son de nadie.
    private static func inSpaces(_ spaces: [Int]) -> Set<CGWindowID> {
        guard !spaces.isEmpty, let copyWindows, let connection = Spaces.connection else { return [] }
        var set: UInt64 = 0, clear: UInt64 = 0
        return Set(copyWindows(connection(), 0, spaces as CFArray, 2, &set, &clear)?.takeRetainedValue() as? [CGWindowID] ?? [])
    }

    /// Activar la app no basta para que esa ventana reciba el teclado: se le avisa como si se hubiera hecho clic en ella.
    private static func makeKey(_ id: CGWindowID, of process: inout ProcessSerialNumber) {
        guard let postRecord else { return }
        var record = [UInt8](repeating: 0, count: 0xF8)
        record[0x04] = 0xF8
        record[0x3A] = 0x10
        for offset in 0x20..<0x30 { record[offset] = 0xFF }
        withUnsafeBytes(of: id) { bytes in for (offset, byte) in bytes.enumerated() { record[0x3C + offset] = byte } }
        for phase: UInt8 in [1, 2] {
            record[0x08] = phase
            _ = postRecord(&process, &record)
        }
    }

    // MARK: Accesibilidad

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    /// Las de este escritorio.
    static func elements(of pid: pid_t) -> [AXUIElement] { windowElements(of: pid) ?? [] }

    /// Las de los demás escritorios. Buscarlas cuesta más: se deja para cuando hace falta.
    static func elementsElsewhere(of pid: pid_t) -> [AXUIElement] {
        let others = inSpaces(spaces().others)
        return describe([pid: ""]).values.filter { others.contains($0.id) }.prefix(4).compactMap(element(of:))
    }

    /// Nulo si la app no contesta a tiempo.
    private static func windowElements(of pid: pid_t) -> [AXUIElement]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        return value(app, kAXWindowsAttribute) as? [AXUIElement]
    }

    private static func identifier(of element: AXUIElement) -> CGWindowID? {
        var id = CGWindowID()
        return windowID?(element, &id) == .success && id != 0 ? id : nil
    }

    private static func element(of item: WindowItem) -> AXUIElement? {
        guard item.pid != getpid() else { return nil }
        if let found = windowElements(of: item.pid)?.first(where: { identifier(of: $0) == item.id }) { return found }
        // La app solo enseña las de este escritorio: las demás se buscan por su número interno, que suele ser bajo.
        guard let elementWithToken else { return nil }
        let limit = Date.now.addingTimeInterval(0.25)
        for number in UInt64(0)..<2000 where Date.now < limit {
            var token = Data()
            withUnsafeBytes(of: item.pid) { token.append(contentsOf: $0) }
            withUnsafeBytes(of: Int32(0)) { token.append(contentsOf: $0) }
            withUnsafeBytes(of: Int32(0x636F_636F)) { token.append(contentsOf: $0) }
            withUnsafeBytes(of: number) { token.append(contentsOf: $0) }
            guard let element = elementWithToken(token as CFData)?.takeRetainedValue(), identifier(of: element) == item.id,
                  value(element, kAXRoleAttribute) as? String == kAXWindowRole else { continue }
            return element
        }
        return nil
    }

    // MARK: Funciones sin documentar

    private typealias CopyWindows = @convention(c) (Int32, UInt32, CFArray, UInt32, UnsafeMutablePointer<UInt64>, UnsafeMutablePointer<UInt64>) -> Unmanaged<CFArray>?
    private typealias Capture = @convention(c) (Int32, UnsafeMutablePointer<CGWindowID>, UInt32, UInt32) -> Unmanaged<CFArray>?
    private typealias SetFront = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private typealias PostRecord = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError
    private typealias ProcessForPID = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias WindowID = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private typealias ElementWithToken = @convention(c) (CFData) -> Unmanaged<AXUIElement>?
    private static let copyWindows: CopyWindows? = Spaces.symbol("SLSCopyWindowsWithOptionsAndTags")
    private static let capture: Capture? = Spaces.symbol("SLSHWCaptureWindowList")
    private static let setFront: SetFront? = Spaces.symbol("_SLPSSetFrontProcessWithOptions")
    private static let postRecord: PostRecord? = Spaces.symbol("SLPSPostEventRecordTo")
    private static let processForPID: ProcessForPID? = Spaces.symbol("GetProcessForPID", in: services)
    private static let windowID: WindowID? = Spaces.symbol("_AXUIElementGetWindow", in: services)
    private static let elementWithToken: ElementWithToken? = Spaces.symbol("_AXUIElementCreateWithRemoteToken", in: services)
    private static let services = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
}
