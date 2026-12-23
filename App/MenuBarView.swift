import SwiftUI

/// Siempre está presente, así que también se encarga de abrir la ventana al arrancar.
struct MenuBarIcon: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: model.memory.pressure == .normal ? "wind" : model.memory.pressure.symbol)
            .accessibilityLabel("Brisa: la memoria \(model.memory.pressure.title.lowercased())")
            .task {
                AppDelegate.openMainWindow = {
                    AppDelegate.showInDock()
                    openWindow(id: "main")
                }
                if !AppDelegate.launchedAtLogin { openWindow(id: "main") }
            }
    }
}

struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Brisa").font(.headline)
                    PressureLabel(pressure: model.memory.pressure).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                SettingsLink { Label("Ajustes", systemImage: "gearshape").labelStyle(.iconOnly) }.buttonStyle(.borderless).help("Temas y ajustes")
                Button("Salir de Brisa", systemImage: "power") { NSApp.terminate(nil) }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Salir de Brisa")
            }
            HStack(spacing: 8) {
                gauge("Memoria", "memorychip", model.memory.fraction, model.memory.used.asMemory, theme.rings[0])
                gauge("Procesador", "cpu", model.cpu, "en uso", theme.rings[1])
                gauge("Disco", "internaldrive", model.disk.fraction, "\(model.disk.free.asSize) libres", theme.rings[2])
            }
            VStack(spacing: 2) {
                ForEach(model.apps.filter { !$0.isProtected }.prefix(5)) { app in
                    MenuBarAppRow(app: app, share: Double(app.bytes) / Double(max(model.apps.first?.bytes ?? 1, 1)))
                }
            }
            .padding(6).background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 14))
            HStack(spacing: 8) {
                Button { open(.clean) } label: {
                    Label(model.suggestedBytes > 0 ? "Limpiar \(model.suggestedBytes.asSize)" : "Limpieza", systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                Button { open(nil) } label: { Label("Abrir Brisa", systemImage: "macwindow").frame(maxWidth: .infinity) }.buttonStyle(.glass)
            }
            .controlSize(.large)
        }
        .padding(14).frame(width: 340)
        .task {
            await model.refreshApps()
            if !model.hasScanned { await model.scan() }
        }
    }

    private func gauge(_ title: String, _ symbol: String, _ value: Double, _ caption: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 6)
                Circle().trim(from: 0, to: min(max(value, 0), 1)).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(value, format: .percent.precision(.fractionLength(0))).font(.callout.weight(.semibold)).monospacedDigit()
            }
            .frame(width: 58, height: 58)
            Label(title, systemImage: symbol).labelStyle(.titleOnly).font(.caption.weight(.medium))
            Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 4)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func open(_ section: AppSection?) {
        if let section { UserDefaults.standard.set(section.rawValue, forKey: "section") }
        if section == .clean { UserDefaults.standard.set(CleanTab.system.rawValue, forKey: "cleanTab") }
        AppDelegate.openMainWindow?()
        NSApp.activate()
        dismiss()
    }
}

private struct MenuBarAppRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let app: AppUsage
    let share: Double
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 9) {
            Image(nsImage: app.icon).resizable().frame(width: 24, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).lineLimit(1)
                GeometryReader { Capsule().fill(theme.rings[0]).frame(width: max(3, $0.size.width * share)) }.frame(height: 3).accessibilityHidden(true)
            }
            Text(app.bytes.asMemory).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            Button("Cerrar \(app.name)", systemImage: "xmark.circle.fill") { model.quit(app) }
                .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(isHovering ? .primary : .tertiary).help("Cerrar \(app.name)")
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(isHovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 9))
        .onHover { isHovering = $0 }
    }
}
