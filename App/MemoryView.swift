import SwiftUI

struct MemoryView: View {
    @Environment(Monitor.self) private var monitor
    @State private var forcing: AppUsage?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                MemoryHeader()
                LazyVStack(spacing: 0) {
                    let largest = Double(max(monitor.apps.first?.bytes ?? 1, 1))
                    ForEach(monitor.apps) { app in
                        AppRow(app: app, share: Double(app.bytes) / largest, isStubborn: monitor.stubborn.contains(app.id)) { forcing = app }
                        if app.id != monitor.apps.last?.id { Hairline().padding(.leading, 66).padding(.trailing, 16) }
                    }
                }
                .padding(.vertical, 6).panel()
                Text("La cifra suma los procesos auxiliares de cada app. En Safari no incluye las pestañas, que macOS cuenta aparte.")
                    .font(.callout).foregroundStyle(Palette.soft).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 24)
        }
        .confirmationDialog("¿Forzar el cierre de \(forcing?.name ?? "")?", isPresented: Binding { forcing != nil } set: { if !$0 { forcing = nil } },
                            presenting: forcing) { app in
            Button("Forzar cierre", role: .destructive) { monitor.forceQuit(app) }
        } message: { _ in Text("Perderás lo que no hayas guardado en esa app.") }
    }
}

private struct MemoryHeader: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme

    var body: some View {
        let memory = monitor.memory, total = Double(max(memory.total, 1))
        let parts: [(String, UInt64, Color)] = [("Apps", memory.app, theme.rings[0]), ("Sistema", memory.wired, theme.rings[1]), ("Comprimida", memory.compressed, theme.rings[2])]
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(eyebrow: "Memoria en uso", title: "\(memory.used.asMemory) de \(memory.total.asMemory)", subtitle: "Cerrar lo que no usas es lo que de verdad libera memoria.")
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Reparto").font(.headline)
                    Spacer()
                    PressureBadge(pressure: monitor.pressure)
                }
                Hairline()
                GeometryReader { proxy in
                    HStack(spacing: 3) {
                        ForEach(parts, id: \.0) { Capsule().fill($0.2).frame(width: max(0, proxy.size.width * Double($0.1) / total - 3)) }
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: 10).background(Palette.chip, in: .capsule).accessibilityHidden(true)
                HStack(spacing: 20) {
                    ForEach(parts, id: \.0) { part in
                        HStack(spacing: 6) {
                            Circle().fill(part.2).frame(width: 9, height: 9)
                            Text(part.0).foregroundStyle(.secondary)
                            Text(part.1.asMemory).monospacedDigit()
                        }
                    }
                }
                .font(.callout)
            }
            .card()
        }
    }
}

private struct AppRow: View {
    @Environment(\.theme) private var theme
    let app: AppUsage
    let share: Double
    let isStubborn: Bool
    let force: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: app.icon).resizable().frame(width: 36, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(app.name).font(.body.weight(.medium)).lineLimit(1)
                    if app.isIdle {
                        Badge(text: "Sin usar", color: .orange).help("Llevas más de 30 minutos sin usarla")
                    }
                }
                ShareBar(share: share, color: theme.rings[0]).frame(height: 5)
            }
            Text(app.bytes.asMemory).monospacedDigit().frame(width: 84, alignment: .trailing)
            Group {
                if app.isProtected {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary).help("Brisa no cierra esta app").accessibilityLabel("Protegida")
                } else if isStubborn {
                    Button("Forzar…", role: .destructive, action: force).help("Sigue abierta: quizá te está pidiendo que guardes")
                } else {
                    Button("Cerrar") { Monitor.shared.quit(app) }.accessibilityLabel("Cerrar \(app.name)")
                }
            }
            .buttonStyle(.pill).frame(width: 84)
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
    }
}

struct ShareBar: View {
    let share: Double
    let color: Color
    var body: some View {
        GeometryReader { Capsule().fill(color).frame(width: max($0.size.height, $0.size.width * min(share, 1))) }.accessibilityHidden(true)
    }
}
