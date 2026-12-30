import SwiftUI

struct MemoryView: View {
    @State private var forcing: AppUsage?
    @State private var isWide = false

    var body: some View {
        // Leído aquí: dentro de `HeldApps`, cambiarlo no redibujaría la lista.
        let showsShare = isWide
        HStack(spacing: 0) {
            Page {
                PageHeader(title: String(localized: "Apps abiertas")) { AppsTabs() }
            } content: {
                HeldApps { shown in
                    let largest = (shown.idle + shown.rest).map(\.app.bytes).max() ?? 1
                    VStack(alignment: .leading, spacing: 24) {
                        if !shown.isReady { LoadingApps().row().rowsCard() } else {
                            if !shown.idle.isEmpty { Block(String(localized: "Sin usar hace más de 30 min")) { list(shown.idle, shown, showsShare ? largest : nil, isIdle: true) } }
                            // Sin el primer bloque son todas: el título sobraría.
                            if shown.idle.isEmpty { list(shown.rest, shown, showsShare ? largest : nil) } else if !shown.rest.isEmpty {
                                Block(String(localized: "El resto, por memoria")) { list(shown.rest, shown, showsShare ? largest : nil) }
                            }
                        }
                    }
                }
            }
            if let app = forcing { ForceColumn(app: app) { forcing = nil }.id(app.id) } else { MemoryColumn() }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 800 } action: { isWide = $0 }
    }

    private func list(_ items: [AppItem], _ shown: ShownApps, _ largest: UInt64?, isIdle: Bool = false) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { item in
                let share = largest.map { Share(value: Double(item.app.bytes) / Double(max($0, 1)), isReview: isIdle) }
                AppRow(item: item, shown: shown, share: share, isChosen: forcing?.id == item.id) { forcing = item.app }.leaves(item)
            }
        }
        .rowsCard()
    }
}

/// Cómo va la memoria. Cada cifra que cambia es una vista aparte: al leerla solo se redibuja ella.
private struct MemoryColumn: View {
    var body: some View {
        SideColumn(title: String(localized: "Memoria")) {
            MemoryState()
        } footer: {
            VStack(alignment: .leading, spacing: 10) {
                Text("Últimos 2 minutos").lettering(.strong)
                MemoryCurve()
                CPUCurve()
            }
        }
    }
}

private struct MemoryCurve: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Curve(value: monitor.memory.fraction, name: String(localized: "Memoria"), history: monitor.memoryHistory) }
}
private struct CPUCurve: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Curve(value: monitor.cpu, name: String(localized: "Procesador"), history: monitor.cpuHistory) }
}
private struct Curve: View {
    @Environment(\.theme) private var theme
    let value: Double
    let name: String
    let history: [Double]
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ColumnLine(label: name, value: value.asPercent).frame(height: 18)
            Sparkline(values: history, color: theme.accent).frame(height: 32).accessibilityHidden(true)
        }
    }
}

private struct MemoryState: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    @State private var showsHelp = false

    var body: some View {
        let memory = monitor.memory, pressure = monitor.pressure
        VStack(alignment: .leading, spacing: 4) {
            if pressure.isTight { CautionIcon(size: 20) }
            Text(pressure.headline).headline(.title)
            Text(pressure.advice).foregroundStyle(Palette.muted)
        }
        VStack(alignment: .leading, spacing: 6) {
            GustMeter(value: min(max((memory.fraction * 100).rounded() / 100, 0), 1)).accessibilityHidden(true)
            HStack(spacing: 4) {
                Text("\(portion(memory.used.asMemory, of: memory.total.asMemory)) en uso").monospacedDigit().foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
                help
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            ColumnLine(label: String(localized: "Apps"), value: memory.app.asMemory)
            ColumnLine(label: String(localized: "Sistema"), value: memory.wired.asMemory)
            ColumnLine(label: String(localized: "Comprimida"), value: memory.compressed.asMemory)
        }
    }

    private var help: some View {
        Button("Reparto de la memoria", systemImage: "info.circle") { showsHelp.toggle() }
            .buttonStyle(IconStyle()).help("Reparto de la memoria").padding(.trailing, -6)
            .popover(isPresented: $showsHelp, arrowEdge: .leading) {
                Text("La cifra de cada app incluye sus procesos auxiliares. En Safari no incluye las pestañas, que macOS cuenta aparte.")
                    .fixedSize(horizontal: false, vertical: true).padding(16).frame(width: 280).presentationBackground(theme.card).themed()
            }
    }
}

/// Forzar el cierre se decide aquí, sin tecla Intro: lo que no esté guardado se pierde.
private struct ForceColumn: View {
    @Environment(Monitor.self) private var monitor
    let app: AppUsage
    let close: () -> Void

    var body: some View {
        SideColumn(title: String(localized: "Qué va a pasar")) {
            Image(nsImage: app.icon).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
            Text("¿Forzar el cierre de \(app.name)?").lettering(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            ColumnBox(isDanger: true) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    CautionIcon(isDanger: true)
                    Text("Perderás lo que no hayas guardado en esa app.")
                }
            }
            Text("Puede que \(app.name) te esté preguntando algo. Mira su ventana antes.").foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        } footer: {
            VStack(spacing: 8) {
                ColumnButton(String(localized: "Cancelar"), .secondary, action: close).keyboardShortcut(.cancelAction)
                ColumnButton(String(localized: "Forzar cierre"), .danger) {
                    monitor.forceQuit(app)
                    close()
                }
            }
        }
        // Si se cierra sola, ya no hay nada que decidir.
        .onChange(of: monitor.apps.contains { $0.id == app.id }) { _, isOpen in if !isOpen { close() } }
    }
}

private struct AppRow: View {
    let item: AppItem
    let shown: ShownApps
    let share: Share?
    let isChosen: Bool
    let force: () -> Void

    var body: some View { LeavingRow(item: item, shown: shown) { content } }

    private var content: some View {
        let app = item.app
        return HStack(spacing: 12) {
            Image(nsImage: app.icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).lettering(.strong).lineLimit(1)
                if item.isStubborn { CautionLine(text: String(localized: "Sigue abierta. Quizá te pide que guardes.")) }
            }
            .accessibilityElement(children: .combine).spoken(item, in: shown)
            Spacer(minLength: 0)
            if let share { share }
            Text(app.bytes.asMemory).monospacedDigit().foregroundStyle(Palette.muted).frame(minWidth: 62, alignment: .trailing)
            Group {
                if app.isProtected {
                    Image(systemName: "lock.fill").foregroundStyle(Palette.muted).help("Brisa no cierra esta app").accessibilityLabel("Brisa no cierra esta app")
                } else if item.isStubborn {
                    Button("Forzar…", action: force).buttonStyle(.pill).fixedSize().accessibilityLabel("Forzar el cierre de \(app.name)")
                } else { QuitButton(item: item).fixedSize() }
            }
            .holds(item, in: shown).frame(width: 84, alignment: app.isProtected ? .center : .trailing)
        }
        .row(minHeight: 48, isChosen: isChosen)
    }
}
