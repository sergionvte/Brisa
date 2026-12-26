import SwiftUI

struct MemoryView: View {
    @Environment(Monitor.self) private var monitor
    @State private var forcing: AppUsage?
    /// Con el puntero o el foco en la lista el orden se congela, para que ninguna app se mueva justo al ir a cerrarla.
    @State private var frozen: [AppUsage.ID]?
    @State private var isPointing = false
    @FocusState private var focused: AppUsage.ID?

    private var apps: [AppUsage] { frozen.map { keepingOrder(monitor.apps, $0) } ?? monitor.apps }

    var body: some View {
        let apps = apps
        Page {
            MemoryHeader()
        } content: {
            Group {
                if apps.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Mirando tus apps…").foregroundStyle(Palette.muted)
                    }
                    .row()
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(apps) { app in
                            AppRow(app: app, isStubborn: monitor.stubborn.contains(app.id), focus: $focused) { forcing = app }
                        }
                    }
                }
            }
            .rowsCard()
            .onHover { isPointing = $0 }
        }
        .onChange(of: isPointing || focused != nil) { _, isFrozen in frozen = isFrozen ? apps.map(\.id) : nil }
        // Las nuevas se quedan en el sitio en que aparecieron.
        .onChange(of: monitor.apps.map(\.id)) { if frozen != nil { frozen = self.apps.map(\.id) } }
        .confirmationDialog("¿Forzar el cierre de \(forcing?.name ?? "")?", isPresented: Binding { forcing != nil } set: { if !$0 { forcing = nil } },
                            presenting: forcing) { app in
            Button("Forzar cierre", role: .destructive) { monitor.forceQuit(app) }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in Text("Perderás lo que no hayas guardado en esa app.") }
    }
}

/// Aparte de la lista: la cifra cambia más a menudo.
private struct MemoryHeader: View {
    @Environment(Monitor.self) private var monitor
    @State private var showsBreakdown = false

    var body: some View {
        let memory = monitor.memory, isTight = monitor.pressure != .normal
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if isTight { CautionIcon(size: 20) }
                Text(monitor.pressure.headline).headline(.title)
            }
            HStack(spacing: 4) {
                let used = portion(memory.used.asMemory, of: memory.total.asMemory)
                Text(isTight ? "\(used) en uso. Cierra lo que no uses." : "\(used) en uso").monospacedDigit()
                Button("Reparto de la memoria", systemImage: "info.circle") { showsBreakdown.toggle() }
                    .buttonStyle(IconStyle()).help("Reparto de la memoria")
                    .popover(isPresented: $showsBreakdown, arrowEdge: .bottom) { MemoryBreakdown().themed() }
            }
            .foregroundStyle(Palette.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MemoryBreakdown: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme

    var body: some View {
        let memory = monitor.memory
        VStack(alignment: .leading, spacing: 8) {
            line(String(localized: "Apps"), memory.app)
            line(String(localized: "Sistema"), memory.wired)
            line(String(localized: "Comprimida"), memory.compressed)
            Text("La cifra de cada app incluye sus procesos auxiliares. En Safari no incluye las pestañas, que macOS cuenta aparte.")
                .foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
        .padding(16).frame(width: 280).presentationBackground(theme.card)
    }

    private func line(_ name: String, _ bytes: UInt64) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(bytes.asMemory).monospacedDigit().foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AppRow: View {
    let app: AppUsage
    let isStubborn: Bool
    let focus: FocusState<AppUsage.ID?>.Binding
    let force: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: app.icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).lettering(.strong).lineLimit(1)
                if app.isIdle { Text("Sin usar hace más de 30 min").lettering(.caption).foregroundStyle(Palette.muted) }
            }
            Spacer(minLength: 0)
            Text(app.bytes.asMemory).monospacedDigit().foregroundStyle(Palette.muted)
            Group {
                if app.isProtected {
                    Image(systemName: "lock.fill").foregroundStyle(Palette.muted).help("Brisa no cierra esta app").accessibilityLabel("Brisa no cierra esta app")
                } else if isStubborn {
                    Button("Forzar…", action: force).help("Sigue abierta: quizá te está pidiendo que guardes").accessibilityLabel("Forzar el cierre de \(app.name)")
                } else {
                    Button("Cerrar") { Monitor.shared.quit(app) }.accessibilityLabel("Cerrar \(app.name)")
                }
            }
            .buttonStyle(.inlinePill).focused(focus, equals: app.id).frame(width: 84)
        }
        .row(minHeight: 52)
    }
}
