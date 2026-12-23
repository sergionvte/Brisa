import SwiftUI

struct MemoryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var forcing: AppUsage?

    var body: some View {
        let largest = Double(model.apps.first?.bytes ?? 1)
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    PressureLabel(pressure: model.memory.pressure).font(.title3.weight(.semibold))
                    Text("\(model.memory.used.asMemory) de \(model.memory.total.asMemory) en uso. Cerrar lo que no usas es lo que de verdad la libera.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            Section {
                ForEach(model.apps) { app in
                    row(app, share: Double(app.bytes) / max(largest, 1))
                }
            } header: { Text("Apps abiertas") } footer: {
                Text("La cifra suma los procesos auxiliares de cada app. En Safari no incluye las pestañas, que macOS cuenta aparte.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .animation(.default, value: model.apps.map(\.id))
        .confirmationDialog("¿Forzar el cierre de \(forcing?.name ?? "")?", isPresented: Binding { forcing != nil } set: { if !$0 { forcing = nil } },
                            presenting: forcing) { app in
            Button("Forzar cierre", role: .destructive) { model.forceQuit(app) }
        } message: { _ in Text("Perderás lo que no hayas guardado en esa app.") }
    }

    private func row(_ app: AppUsage, share: Double) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: app.icon).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(app.name).font(.body.weight(.medium)).lineLimit(1)
                    if app.isIdle {
                        Text("Sin usar \(app.lastUsed, format: .relative(presentation: .named))")
                            .font(.caption).padding(.horizontal, 7).padding(.vertical, 2)
                            .background(.orange.opacity(0.18), in: .capsule)
                    }
                }
                GeometryReader { proxy in
                    Capsule().fill(theme.rings[0]).frame(width: max(4, proxy.size.width * share))
                }
                .frame(height: 6).accessibilityHidden(true)
            }
            Text(app.bytes.asMemory).monospacedDigit().frame(width: 80, alignment: .trailing)
            Group {
                if app.isProtected {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        .help("Brisa no cierra esta app").accessibilityLabel("Protegida")
                } else if model.stubborn.contains(app.id) {
                    Button("Forzar…", role: .destructive) { forcing = app }
                        .help("Sigue abierta: quizá te está pidiendo que guardes")
                } else {
                    Button("Cerrar") { model.quit(app) }.accessibilityLabel("Cerrar \(app.name)")
                }
            }
            .frame(width: 80)
        }
        .padding(.vertical, 5)
    }
}
