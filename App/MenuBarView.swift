import SwiftUI

/// Siempre está presente, así que también se encarga de abrir la ventana al arrancar.
struct MenuBarIcon: View {
    @Environment(Monitor.self) private var monitor
    @Environment(Utilities.self) private var utilities
    @Environment(\.openWindow) private var openWindow

    /// Solo una memoria al límite tapa la taza: si no, parecería que ya no se mantiene despierto.
    private var symbol: String {
        if utilities.isAwake && monitor.pressure != .critical { return "cup.and.saucer.fill" }
        return monitor.pressure == .normal ? "wind" : monitor.pressure.symbol
    }

    var body: some View {
        Image(systemName: symbol)
            .accessibilityLabel("Brisa. Memoria: \(monitor.pressure.title.lowercased())\(utilities.isAwake ? ". Manteniendo el Mac despierto" : "")")
            .task {
                AppDelegate.openMainWindow = {
                    AppDelegate.showInDock()
                    openWindow(id: "main")
                }
                if !AppDelegate.launchedAtLogin { openWindow(id: "main") }
            }
    }
}

/// Se actualiza cada segundo mientras está abierto y se detiene al cerrarlo; el ritmo lo marca `Monitor`.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 10) {
            header
            HStack(spacing: 10) {
                LiveMeter(title: "Memoria", color: theme.rings[0], value: \.memory.fraction, history: \.memoryHistory)
                LiveMeter(title: "Procesador", color: theme.rings[1], value: \.cpu, history: \.cpuHistory)
            }
            QuickUtilities()
            DiskRow()
            LiveApps()
            HStack(spacing: 8) {
                Button { open(.clean) } label: {
                    Label(model.suggestedBytes > 0 ? "Limpiar \(model.suggestedBytes.asSize)" : "Limpiar", systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                Button { open(nil) } label: { Label("Abrir Brisa", systemImage: "macwindow").frame(maxWidth: .infinity) }.buttonStyle(.glass)
            }
            .controlSize(.large)
        }
        .padding(14).frame(width: 348)
        .background { Backdrop(theme: theme) }
        .background { PanelProbe() }
        .task { if !model.hasScanned { await model.scan() } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Glyph(icon: .wind, color: theme.accent, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Brisa").font(.system(.headline, design: .rounded, weight: .bold))
                LivePressure()
            }
            Spacer()
            Group {
                SettingsLink { Label("Ajustes", systemImage: "gearshape.fill") }.help("Ajustes")
                Button("Salir de Brisa", systemImage: "power") { NSApp.terminate(nil) }.help("Salir de Brisa")
            }
            .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
        }
    }

    private func open(_ section: AppSection?) {
        if let section { UserDefaults.standard.set(section.rawValue, forKey: "section") }
        if section == .clean { UserDefaults.standard.set(CleanTab.system.rawValue, forKey: "cleanTab") }
        AppDelegate.openMainWindow?()
        NSApp.activate()
        dismiss()
    }
}

private struct LivePressure: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { PressureLabel(pressure: monitor.pressure).font(.callout).foregroundStyle(.secondary) }
}

private struct LiveMeter: View {
    @Environment(Monitor.self) private var monitor
    let title: String
    let color: Color
    let value: KeyPath<Monitor, Double>
    let history: KeyPath<Monitor, [Double]>

    var body: some View {
        let value = monitor[keyPath: value]
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Ring(value: value, color: color, width: 6).frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 0) {
                    Text(value.asPercent).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
                    Text(title).font(.caption).foregroundStyle(.secondary)
                }
            }
            Sparkline(values: monitor[keyPath: history], color: color).frame(height: 30)
        }
        .card(padding: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title).accessibilityValue(value.asPercent)
    }
}

private struct DiskRow: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Disco").fontWeight(.medium)
                Spacer()
                Text("\(monitor.disk.free.asSize) libres").foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout)
            ShareBar(share: monitor.disk.fraction, color: theme.rings[2]).frame(height: 7).background(.primary.opacity(0.1), in: .capsule)
        }
        .card(padding: 12)
        .accessibilityElement(children: .combine)
    }
}

private struct LiveApps: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        let apps = monitor.apps.filter { !$0.isProtected }.prefix(5), largest = Double(max(apps.first?.bytes ?? 1, 1))
        VStack(spacing: 0) {
            ForEach(apps) { MenuBarAppRow(app: $0, share: Double($0.bytes) / largest) }
        }
        .padding(6).frame(maxWidth: .infinity).panel(radius: 18)
    }
}

private struct MenuBarAppRow: View {
    @Environment(\.theme) private var theme
    let app: AppUsage
    let share: Double
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).lineLimit(1)
                ShareBar(share: share, color: theme.rings[0]).frame(height: 4)
            }
            Text(app.bytes.asMemory).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            Button("Cerrar \(app.name)", systemImage: "xmark.circle.fill") { Monitor.shared.quit(app) }
                .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(isHovering ? .primary : .tertiary).help("Cerrar \(app.name)")
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(.primary.opacity(isHovering ? 0.08 : 0), in: .rect(cornerRadius: 12))
        .onHover { isHovering = $0 }
    }
}
