import SwiftUI

/// Las utilidades del panel de la barra de menús, colocadas como allí. Se ordenan arrastrándolas.
struct ToolsMenuEditor: View {
    private static let columns = 4, row = 68.0, gap = 4.0
    private struct Drag: Equatable { let utility: Utility, start: Int; var index: Int, shift: CGSize }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let menu = ToolsMenu.shared
    @State private var drag: Drag?
    @State private var width = 0.0
    /// Si macOS corta el gesto sin avisar, se suelta igualmente.
    @GestureState private var isHeld = false

    private var step: CGSize { CGSize(width: (width + Self.gap) / Double(Self.columns), height: Self.row + Self.gap) }

    var body: some View {
        let tools = menu.utilities, missing = Utility.allCases.filter { !menu.contains($0) }, slots = tools.count + (menu.isFull ? 0 : 1)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("En el menú de la barra").lettering(.strong)
                Spacer(minLength: 8)
                Text("\(tools.count) de \(MenuTools.limit)").monospacedDigit().foregroundStyle(Palette.muted)
            }
            ZStack(alignment: .topLeading) {
                ForEach(Array(tools.enumerated()), id: \.element) { index, utility in
                    let isDragged = drag?.utility == utility
                    MenuTile(utility: utility, isDragged: isDragged, remove: { change { menu.set(utility, false) } })
                        .accessibilityActions {
                            if index > 0 { Button("Mover antes") { menu.move(utility, to: index - 1) } }
                            if index < tools.count - 1 { Button("Mover después") { menu.move(utility, to: index + 1) } }
                            Button("Quitar del menú") { menu.set(utility, false) }
                        }
                        .contextMenu {
                            if index > 0 { Button("Mover antes") { change { menu.move(utility, to: index - 1) } } }
                            if index < tools.count - 1 { Button("Mover después") { change { menu.move(utility, to: index + 1) } } }
                            Button("Quitar del menú") { change { menu.set(utility, false) } }
                        }
                        .frame(width: max(step.width - Self.gap, 0), height: Self.row)
                        .offset(offset(of: index, utility))
                        .zIndex(isDragged ? 1 : 0)
                        .animation(reduceMotion || isDragged ? nil : .snappy(duration: 0.24), value: place(of: index, utility))
                        .gesture(DragGesture(minimumDistance: 4).updating($isHeld) { _, held, _ in held = true }.onChanged { move(utility, index, $0.translation) }.onEnded { _ in drop() })
                }
                if !menu.isFull {
                    Menu { ForEach(missing) { utility in Button(utility.name) { change { menu.set(utility, true) } } } } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 40, height: 40)
                                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.muted.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])) }
                            Text("Añadir").font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                        .contentShape(.rect)
                    }
                    .menuStyle(.button).buttonStyle(BareStyle()).menuIndicator(.hidden)
                    .frame(width: max(step.width - Self.gap, 0), height: Self.row).offset(spot(tools.count))
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: Double((slots + Self.columns - 1) / Self.columns) * step.height - Self.gap, alignment: .topLeading)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
            .onChange(of: isHeld) { if !isHeld { drop() } }
            Text("Arrástralas para ordenarlas.").lettering(.caption).foregroundStyle(Palette.muted)
        }
        .card()
    }

    private func change(_ action: () -> Void) { withAnimation(reduceMotion ? nil : .snappy(duration: 0.24), action) }
    private func spot(_ index: Int) -> CGSize { CGSize(width: Double(index % Self.columns) * step.width, height: Double(index / Self.columns) * step.height) }

    /// El sitio que le toca mientras se arrastra otra: las de en medio le hacen hueco.
    private func place(of index: Int, _ utility: Utility) -> Int {
        guard let drag, drag.utility != utility else { return drag?.start ?? index }
        if index > drag.start && index <= drag.index { return index - 1 }
        return index < drag.start && index >= drag.index ? index + 1 : index
    }
    private func offset(of index: Int, _ utility: Utility) -> CGSize {
        let spot = spot(place(of: index, utility))
        guard let drag, drag.utility == utility else { return spot }
        return CGSize(width: spot.width + drag.shift.width, height: spot.height + drag.shift.height)
    }
    private func move(_ utility: Utility, _ index: Int, _ shift: CGSize) {
        guard width > 0 else { return }
        let start = drag?.start ?? index, from = spot(start)
        let column = min(max(Int(((from.width + shift.width) / step.width).rounded()), 0), Self.columns - 1), row = max(Int(((from.height + shift.height) / step.height).rounded()), 0)
        let now = min(row * Self.columns + column, menu.utilities.count - 1)
        if let drag, drag.index != now { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        drag = Drag(utility: utility, start: start, index: now, shift: shift)
    }
    private func drop() {
        guard let drag else { return }
        change {
            menu.move(drag.utility, to: drag.index)
            self.drag = nil
        }
    }
}

private struct MenuTile: View {
    let utility: Utility
    let isDragged: Bool
    let remove: () -> Void
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 5) {
            Glyph(icon: utility.icon, size: 40, fill: utility.isOn ? .on : .neutral)
                .overlay(alignment: .topTrailing) {
                    if isHovering && !isDragged {
                        Button("Quitar del menú", systemImage: "xmark", action: remove).labelStyle(.iconOnly).buttonStyle(.plain)
                            .font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 18, height: 18).background(.regularMaterial, in: .circle).contentShape(.circle)
                            .offset(x: 7, y: -7).help("Quitar del menú")
                    }
                }
            Text(utility.shortName).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect)
        .scaleEffect(isDragged ? 1.06 : 1)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .ignore).accessibilityLabel(utility.name)
    }
}

/// En las opciones de cada una: si sale en el panel de la barra de menús.
struct MenuToggle: View {
    private let menu = ToolsMenu.shared
    let utility: Utility

    var body: some View {
        let isIn = menu.contains(utility), isLocked = menu.isFull && !isIn
        Divider()
        Toggle("En el menú de la barra", isOn: Binding { isIn } set: { menu.set(utility, $0) }).disabled(isLocked)
        if isLocked { Text("Ya hay \(MenuTools.limit). Quita una del menú para poner esta.").foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
    }
}
