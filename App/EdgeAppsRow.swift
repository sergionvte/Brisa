import SwiftUI
import UniformTypeIdentifiers

/// «Todas las apps» y las que hacen algo distinto en los bordes del trackpad.
struct EdgeAppsRow: View {
    @Binding var actions: EdgeActions
    @Binding var selected: String?

    var body: some View {
        FlowRow(spacing: 8) {
            pill(nil, String(localized: "Todas las apps"), icon: nil)
            ForEach(actions.apps) { app in pill(app.id, app.name, icon: Self.path(of: app.id).map(Icons.icon)) }
            Menu {
                ForEach(Self.open(besides: actions.apps), id: \.id) { app in
                    Button { add(app) } label: { Label { Text(app.name) } icon: { Self.path(of: app.id).map { Image(nsImage: Icons.icon(for: $0)) } } }
                }
                Divider()
                Button("Elegir otra…", action: choose)
            } label: { Label("Añadir app", systemImage: "plus") }
                .menuStyle(.button).buttonStyle(.pill).menuIndicator(.hidden).fixedSize()
        }
    }

    private func pill(_ id: String?, _ name: String, icon: NSImage?) -> some View {
        Button { selected = id } label: {
            HStack(spacing: 6) {
                if let icon { Image(nsImage: icon).resizable().frame(width: 16, height: 16).accessibilityHidden(true) }
                Text(name).lineLimit(1).truncationMode(.middle).frame(maxWidth: 160).fixedSize()
            }
        }
        .buttonStyle(ChoiceStyle(isSelected: selected == id)).accessibilityAddTraits(selected == id ? .isSelected : [])
    }

    private func add(_ app: EdgeActions.App) {
        if !actions.apps.contains(where: { $0.id == app.id }) {
            var app = app
            if let first = Self.suggestion(for: app.id) { app.edges[.bottom] = .does(first) }
            actions.apps.append(app)
        }
        selected = app.id
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.prompt = String(localized: "Añadir")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        add(.init(id: id, name: Self.name(of: url)))
    }

    private static func path(of id: String) -> String? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path }
    private static func name(of url: URL) -> String { FileManager.default.displayName(atPath: url.path).replacing(/\.app$/, with: "") }

    /// Las abiertas con ventana propia, sin Brisa ni las que ya están.
    private static func open(besides apps: [EdgeActions.App]) -> [EdgeActions.App] {
        let known = Set(apps.map(\.id) + [Bundle.main.bundleIdentifier ?? ""])
        var seen = known
        return NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap { app in
            guard let id = app.bundleIdentifier, seen.insert(id).inserted else { return nil }
            return .init(id: id, name: app.localizedName ?? id)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Para no empezar de cero: pestañas en un navegador y deshacer en una app de escribir.
    private static func suggestion(for id: String) -> EdgeActions.Slide? {
        let web = URL(string: "https://example.com").map(NSWorkspace.shared.urlsForApplications(toOpen:)) ?? []
        if web.contains(where: { Bundle(url: $0)?.bundleIdentifier == id }) { return .tabs }
        return NSWorkspace.shared.urlsForApplications(toOpen: UTType.plainText).contains { Bundle(url: $0)?.bundleIdentifier == id } ? .undo : nil
    }
}

/// Una opción de una fila: la elegida va marcada.
private struct ChoiceStyle: ButtonStyle {
    let isSelected: Bool
    @Environment(\.theme) private var theme
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.fontWeight(isSelected ? .semibold : .regular)
            .padding(.horizontal, 14).frame(minHeight: 28)
            .foregroundStyle(isSelected || isHovering ? Palette.ink : Palette.muted)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(isSelected ? theme.glow : theme.track)
                HoverGust(isHovering: isHovering, color: theme.accent, radius: 11)
            }
            .contrastBorder(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .pressable(configuration.isPressed, isHovering: isHovering)
            .contentShape(.rect).contentShape(.focusEffect, .rect(cornerRadius: 11))
            .onHover { isHovering = $0 }
    }
}

/// Una fila que sigue en la línea de abajo cuando no cabe.
struct FlowRow: Layout {
    let spacing: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(subviews, in: proposal.width ?? .infinity).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(subviews, in: bounds.width).points) { view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified) }
    }

    private func place(_ views: Subviews, in width: Double) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x = 0.0, y = 0.0, line = 0.0, widest = 0.0
        for size in views.map({ $0.sizeThatFits(.unspecified) }) {
            if x > 0 && x + size.width > width { (x, y, line) = (0, y + line + spacing, 0) }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            (line, widest) = (max(line, size.height), max(widest, x - spacing))
        }
        return (points, CGSize(width: widest, height: y + line))
    }
}
