import SwiftUI

struct AppItem: Identifiable {
    let app: AppUsage
    let isClosed: Bool
    let isStubborn: Bool
    var id: pid_t { app.id }
}

struct ShownApps {
    /// Falso hasta la primera lectura.
    let isReady: Bool
    let idle: [AppItem]
    let rest: [AppItem]
    fileprivate let focused: FocusState<pid_t?>.Binding
    fileprivate let spoken: AccessibilityFocusState<pid_t?>.Binding
}

/// Las apps abiertas para una lista. Con el puntero, el foco o VoiceOver en ella no se mueve nada, para que ninguna
/// cambie de sitio justo al ir a cerrarla: ni siquiera desaparece la que ya se cerró.
struct HeldApps<Content: View>: View {
    @Environment(Monitor.self) private var monitor
    /// En el panel de la barra: solo unas pocas, y ninguna que no se pueda cerrar.
    var isMenu = false
    @ViewBuilder let content: (ShownApps) -> Content
    @State private var frozen: (groups: AppGroups<pid_t>, apps: [pid_t: AppUsage])?
    @State private var isPointing = false
    @FocusState private var focused: pid_t?
    @AccessibilityFocusState private var spoken: pid_t?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let live = isMenu ? monitor.apps.filter { !$0.isProtected } : monitor.apps
        let groups = frozen?.groups ?? AppGroups(live.map { .init(id: $0.id, isIdle: $0.isIdle) }, limit: isMenu ? 5 : nil)
        // El panel no enseña la lista de la última vez: se abre para un momento y engañaría.
        let isReady = isMenu ? monitor.appsAreFresh : !monitor.apps.isEmpty
        let current = Dictionary(live.map { ($0.id, $0) }) { first, _ in first }
        content(ShownApps(isReady: isReady, idle: items(groups.idle, current), rest: items(groups.rest, current), focused: $focused, spoken: $spoken))
            .onHover { isPointing = $0 }
            .onChange(of: (isPointing || focused != nil || spoken != nil) && isReady && !groups.isEmpty) { _, isHeld in
                // Al soltarla se cierran los huecos de las que se cerraron desde aquí.
                let hasGaps = !isHeld && frozen?.apps.keys.contains { current[$0] == nil && monitor.asked.contains($0) } == true
                withAnimation(hasGaps && !reduceMotion ? .smooth(duration: 0.2) : nil) { frozen = isHeld ? (groups, current) : nil }
            }
            .onChange(of: live.map(\.id)) { _, ids in
                guard !isMenu, frozen != nil else { return }
                frozen?.groups.append(ids)
                frozen?.apps.merge(current) { _, new in new }
            }
    }

    private func items(_ ids: [pid_t], _ current: [pid_t: AppUsage]) -> [AppItem] {
        ids.compactMap { id in
            (current[id] ?? frozen?.apps[id]).map { AppItem(app: $0, isClosed: current[id] == nil, isStubborn: current[id] != nil && monitor.stubborn.contains(id)) }
        }
    }
}

extension View {
    /// Al irse de la lista, solo se la lleva el viento si se ha pedido cerrarla aquí: las demás se van sin moverse.
    func leaves(_ item: AppItem) -> some View {
        transition(Monitor.shared.asked.contains(item.id) ? AnyTransition(Wind.leaving(0)) : .identity)
    }
    /// El botón de una app: mientras tenga el foco, la lista no se mueve.
    func holds(_ item: AppItem, in shown: ShownApps) -> some View { focused(shown.focused, equals: item.id).spoken(item, in: shown) }
    /// Lo mismo cuando VoiceOver está en su nombre.
    func spoken(_ item: AppItem, in shown: ShownApps) -> some View { accessibilityFocused(shown.spoken, equals: item.id) }
}

/// Una app de la lista. Cerrada, se va con el viento y su hueco se queda mientras el puntero esté en ella: nada cambia de sitio debajo de él.
struct LeavingRow<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: AppItem
    let shown: ShownApps
    var height: CGFloat = 48
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            if item.isClosed {
                Color.clear.frame(height: height).accessibilityElement().accessibilityLabel("\(item.app.name). \(String(localized: "Cerrada"))").spoken(item, in: shown)
            } else { content.transition(Wind()) }
        }
        // Solo la que se ha pedido cerrar aquí.
        .animation(reduceMotion || !Monitor.shared.asked.contains(item.id) ? nil : .timingCurve(0.5, 0, 0.8, 0.4, duration: 0.23), value: item.isClosed)
    }
}

/// «Cerrar», igual en la ventana y en el panel.
struct QuitButton: View {
    let item: AppItem
    var body: some View {
        let name = item.app.name
        Button(item.isClosed ? String(localized: "Cerrada") : String(localized: "Cerrar")) { Monitor.shared.quit(item.app) }
            .buttonStyle(.pill).disabled(item.isClosed).help("Cerrar \(name)")
            .accessibilityLabel(item.isClosed ? "\(name). \(String(localized: "Cerrada"))" : String(localized: "Cerrar \(name)"))
    }
}

struct LoadingApps: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Mirando tus apps…").foregroundStyle(Palette.muted)
        }
    }
}
