import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @AppStorage("cleanTab") private var cleanTab = CleanTab.system
    @AppStorage("appsTab") private var appsTab = AppsTab.open
    @Binding var section: AppSection

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 18) {
                    HStack(alignment: .top) {
                        RingGauge(title: "Memoria", value: model.memory.fraction, color: theme.rings[0],
                                  caption: "\(model.memory.used.asMemory) de \(model.memory.total.asMemory)")
                        RingGauge(title: "Procesador", value: model.cpu, color: theme.rings[1], caption: "en uso ahora")
                        RingGauge(title: "Disco", value: model.disk.fraction, color: theme.rings[2], caption: "\(model.disk.free.asSize) libres")
                    }
                    PressureLabel(pressure: model.memory.pressure).foregroundStyle(.secondary)
                }
                .card()
                cleanCard
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 16) {
                    tile("Cerrar apps", "xmark.app", model.apps.first.map { "\($0.name) usa \($0.bytes.asMemory)" } ?? "Libera memoria") {
                        appsTab = .open; section = .apps
                    }
                    tile("Carpetas de desarrollo", "chevron.left.forwardslash.chevron.right", ".venv, node_modules, target, .git…") {
                        cleanTab = .development; section = .clean
                    }
                    tile("Organizar archivos", "folder", "Por tipo, y se puede deshacer") { section = .organize }
                    tile("Desinstalar apps", "trash", "Con los restos que dejan") { appsTab = .installed; section = .apps }
                }
            }
            .padding(20)
        }
    }

    private var cleanCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                if model.hasScanned {
                    Text(model.suggestedBytes > 0 ? "\(model.suggestedBytes.asSize) para limpiar" : "Todo limpio")
                        .font(.title.weight(.semibold)).monospacedDigit()
                    Text("Cachés, temporales y registros. Verás la lista antes de tocar nada.").foregroundStyle(.secondary)
                } else {
                    ProgressView("Analizando…").controlSize(.small)
                }
            }
            Spacer()
            Button("Revisar", systemImage: "sparkles") { cleanTab = .system; section = .clean }
                .buttonStyle(.glassProminent).controlSize(.extraLarge)
        }
        .card()
    }

    private func tile(_ title: String, _ symbol: String, _ caption: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title2).foregroundStyle(theme.accent).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(caption).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .card().contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct PressureLabel: View {
    let pressure: MemorySnapshot.Pressure
    var body: some View {
        Label { Text("La memoria \(pressure.title.lowercased())") } icon: {
            Image(systemName: pressure.symbol).foregroundStyle(pressure.color)
        }
    }
}
