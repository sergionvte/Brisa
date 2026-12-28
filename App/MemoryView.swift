import SwiftUI

struct MemoryView: View {
    @Environment(Monitor.self) private var monitor
    @State private var forcing: AppUsage?

    var body: some View {
        Page {
            MemoryHeader()
        } content: {
            HeldApps { shown in
                VStack(alignment: .leading, spacing: 24) {
                    if !shown.isReady { LoadingApps().row().rowsCard() } else {
                        if !shown.idle.isEmpty { Block(String(localized: "Sin usar hace más de 30 min")) { list(shown.idle, shown) } }
                        // Sin el primer bloque son todas: el título sobraría.
                        if shown.idle.isEmpty { list(shown.rest, shown) } else if !shown.rest.isEmpty {
                            Block(String(localized: "El resto, por memoria")) { list(shown.rest, shown) }
                        }
                    }
                }
            }
        }
        .confirmationDialog("¿Forzar el cierre de \(forcing?.name ?? "")?", isPresented: Binding { forcing != nil } set: { if !$0 { forcing = nil } },
                            presenting: forcing) { app in
            Button("Forzar cierre", role: .destructive) { monitor.forceQuit(app) }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in Text("Perderás lo que no hayas guardado en esa app.") }
    }

    private func list(_ items: [AppItem], _ shown: ShownApps) -> some View {
        LazyVStack(spacing: 0) { ForEach(items) { item in AppRow(item: item, shown: shown) { forcing = item.app } } }.rowsCard()
    }
}

/// Aparte de la lista: la cifra cambia más a menudo.
private struct MemoryHeader: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    @State private var showsHelp = false

    var body: some View {
        let memory = monitor.memory, isTight = monitor.pressure.isTight, used = portion(memory.used.asMemory, of: memory.total.asMemory)
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    if isTight { CautionIcon(size: 20) }
                    Text(monitor.pressure.headline).headline(.title)
                }
                Text(isTight ? "\(used) en uso. Cierra lo que no uses." : "\(used) en uso").monospacedDigit().foregroundStyle(Palette.soft)
            }
            HStack(spacing: 24) {
                part(String(localized: "Apps"), memory.app)
                part(String(localized: "Sistema"), memory.wired)
                part(String(localized: "Comprimida"), memory.compressed)
                Button("Reparto de la memoria", systemImage: "info.circle") { showsHelp.toggle() }
                    .buttonStyle(IconStyle()).help("Reparto de la memoria").padding(.leading, -8)
                    .popover(isPresented: $showsHelp, arrowEdge: .bottom) {
                        Text("La cifra de cada app incluye sus procesos auxiliares. En Safari no incluye las pestañas, que macOS cuenta aparte.")
                            .fixedSize(horizontal: false, vertical: true).padding(16).frame(width: 280).presentationBackground(theme.card).themed()
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func part(_ name: String, _ bytes: UInt64) -> some View {
        HStack(spacing: 5) {
            Text(name).foregroundStyle(Palette.soft)
            Text(bytes.asMemory).fontWeight(.semibold).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AppRow: View {
    let item: AppItem
    let shown: ShownApps
    let force: () -> Void

    var body: some View {
        let app = item.app
        HStack(spacing: 12) {
            Image(nsImage: app.icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).lettering(.strong).lineLimit(1)
                if item.isStubborn { CautionLine(text: String(localized: "Sigue abierta. Quizá te pide que guardes.")) }
            }
            .accessibilityElement(children: .combine).spoken(item, in: shown)
            Spacer(minLength: 0)
            if !item.isClosed { Text(app.bytes.asMemory).monospacedDigit().foregroundStyle(Palette.muted) }
            Group {
                if app.isProtected {
                    Image(systemName: "lock.fill").foregroundStyle(Palette.muted).help("Brisa no cierra esta app").accessibilityLabel("Brisa no cierra esta app")
                } else if item.isStubborn {
                    Button("Forzar…", action: force).buttonStyle(.pill).fixedSize().accessibilityLabel("Forzar el cierre de \(app.name)")
                } else { QuitButton(item: item).fixedSize() }
            }
            .holds(item, in: shown).frame(width: 84, alignment: app.isProtected ? .center : .trailing)
        }
        .row(minHeight: 48)
    }
}
