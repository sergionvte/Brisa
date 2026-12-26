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
            .accessibilityLabel("Brisa. " + monitor.pressure.headline + (utilities.isAwake ? ". " + String(localized: "Manteniendo el Mac despierto") : ""))
            .task {
                AppDelegate.openMainWindow = {
                    AppDelegate.showInDock()
                    openWindow(id: "main")
                }
                AppDelegate.openAtLaunch()
            }
    }
}

/// Se actualiza cada segundo mientras está abierto y se detiene al cerrarlo; el ritmo lo marca `Monitor`.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                LivePressure()
                Spacer(minLength: 0)
                Menu("Más opciones", systemImage: "ellipsis") {
                    Button("Ajustes…") { open(.settings) }
                    Button("Salir de Brisa") { NSApp.terminate(nil) }
                }
                .menuStyle(.button).buttonStyle(IconStyle()).menuIndicator(.hidden).fixedSize().help("Más opciones")
            }
            HStack(spacing: 12) {
                LiveMeter(title: String(localized: "Memoria"), value: \.memory.fraction, history: \.memoryHistory)
                LiveMeter(title: String(localized: "Procesador"), value: \.cpu, history: \.cpuHistory)
            }
            DiskRow()
            QuickUtilities()
            LiveApps()
            HStack(spacing: 8) {
                if model.isWorthCleaning {
                    Button { open(.clean) } label: { Text("Revisar \(model.suggestedBytes.asSize)").frame(maxWidth: .infinity) }.buttonStyle(.primaryPill)
                    Button("Abrir Brisa") { open(nil) }.buttonStyle(.pill)
                } else {
                    Button { open(nil) } label: { Text("Abrir Brisa").frame(maxWidth: .infinity) }.buttonStyle(.primaryPill)
                }
            }
            .controlSize(.large)
        }
        .padding(12).frame(width: 320)
        .background { Backdrop(theme: theme) }
        .background { PanelProbe() }
        .task { if !model.hasScanned { await model.scan() } }
    }

    private func open(_ section: AppSection?) {
        if section == .clean { UserDefaults.standard.set(CleanTab.system.rawValue, forKey: "cleanTab") }
        AppDelegate.open(section)
        dismiss()
    }
}

private struct LivePressure: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        HStack(spacing: 6) {
            if monitor.pressure != .normal { CautionIcon() }
            Text(monitor.pressure.headline).lettering(.strong)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LiveMeter: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    let title: String
    let value: KeyPath<Monitor, Double>
    let history: KeyPath<Monitor, [Double]>

    var body: some View {
        let value = monitor[keyPath: value].asPercent
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).lettering(.section)
                Text(title).foregroundStyle(Palette.muted)
            }
            .lineLimit(1)
            Sparkline(values: monitor[keyPath: history], color: theme.accent).frame(height: 32)
        }
        .card(padding: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title).accessibilityValue(value)
    }
}

private struct DiskRow: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        HStack {
            Text("Disco").lettering(.strong)
            Spacer()
            Text("\(monitor.disk.free.asSize) libres").monospacedDigit().foregroundStyle(Palette.soft)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LiveApps: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        VStack(spacing: 4) {
            ForEach(monitor.apps.filter { !$0.isProtected }.prefix(3)) { app in
                HStack(spacing: 8) {
                    Image(nsImage: app.icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                    Text(app.name).lettering(.strong).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(app.bytes.asMemory).monospacedDigit().foregroundStyle(Palette.muted)
                    Button("Cerrar \(app.name)", systemImage: "xmark") { Monitor.shared.quit(app) }
                        .buttonStyle(IconStyle()).foregroundStyle(Palette.muted).help("Cerrar \(app.name)")
                }
            }
        }
        // El hueco de tres filas, para que el panel no crezca al llegar la lista.
        .frame(minHeight: 92, alignment: .top).card(padding: 12)
    }
}
