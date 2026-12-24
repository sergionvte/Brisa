import SwiftUI

struct OverviewView: View {
    @AppStorage("cleanTab") private var cleanTab = CleanTab.system
    @AppStorage("appsTab") private var appsTab = AppsTab.open
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @Binding var section: AppSection

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 28) {
                    Hero { cleanTab = .system; section = .clean }
                    ReclaimCard { cleanTab = .system; section = .clean }.frame(width: 320)
                }
                HStack(alignment: .top, spacing: 14) {
                    HealthCard()
                    TopAppsCard { appsTab = .open; section = .apps }.frame(width: 270)
                }
                // Fijo: medir el contenido en cada lectura gasta procesador.
                .frame(height: 272)
                HStack(spacing: 10) {
                    shortcut("Cerrar apps", .closeApp) { appsTab = .open; section = .apps }
                    shortcut("Organizar", .organize) { section = .organize }
                    shortcut("Desinstalar", .uninstall) { appsTab = .installed; section = .apps }
                    if isDeveloper { shortcut("Desarrollo", .code) { cleanTab = .development; section = .clean } }
                }
                .controlSize(.extraLarge)
            }
            .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 18)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func shortcut(_ title: String, _ icon: BrisaIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconView(icon: icon, size: 17)
                Text(title)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.pill)
    }
}

/// Realce al pasar el ratón y al pulsar.
struct LiftStyle: ButtonStyle {
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.04 : isHovering ? 0.05 : 0)
            .contentShape(.rect(cornerRadius: 22))
            .onHover { isHovering = $0 }
    }
}

// Cada medidor es una vista aparte: al cambiar un número solo se redibuja él.

/// Por debajo de esto no compensa molestar.
private extension AppModel { var isWorthCleaning: Bool { suggestedBytes >= 50_000_000 } }

private struct Hero: View {
    @Environment(AppModel.self) private var model
    let review: () -> Void

    var body: some View {
        let isWorthIt = model.isWorthCleaning
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "Tu Mac")
            Text(!model.hasScanned ? "Mirando\ntu Mac…" : isWorthIt ? "Recupera\n\(model.suggestedBytes.asSize)" : "Tu Mac\nestá al día")
                .headline(50).foregroundStyle(Palette.ink).lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Text(!model.hasScanned || isWorthIt ? "Archivos que tu Mac ya no necesita. Verás la lista antes de tocar nada." : "No hay nada importante que limpiar ahora mismo.")
                .font(.title3).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(isWorthIt ? "Revisar" : "Ver detalles", action: review).buttonStyle(.primaryPill)
                Button("Analizar") { Task { await model.scan() } }.buttonStyle(.pill).disabled(model.isWorking)
                if model.isWorking { ProgressView().controlSize(.small) }
            }
            .controlSize(.extraLarge).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Qué se puede quitar, por tipo. Lleva a la lista completa.
private struct ReclaimCard: View {
    @Environment(AppModel.self) private var model
    let review: () -> Void
    private static let limit = 4

    var body: some View {
        let groups = Dictionary(grouping: model.items, by: \.category).map { (category: $0.key, bytes: $0.value.reduce(0) { $0 + $1.bytes }) }
            .filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
        let shown = groups.prefix(Self.limit), total = groups.reduce(0) { $0 + $1.bytes }
        Button(action: review) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Todo lo encontrado").font(.headline)
                    Spacer()
                    if model.hasScanned { Badge(text: "Analizado", color: .green) }
                }
                Hairline()
                Text(model.hasScanned ? total.asSize : "—").headline(30)
                GeometryReader { proxy in
                    HStack(spacing: 3) {
                        ForEach(shown, id: \.category) { group in
                            Capsule().fill(group.category.color).frame(width: max(5, (proxy.size.width - 12) * Double(group.bytes) / Double(max(total, 1))))
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: 7).background(Palette.chip, in: .capsule).clipShape(.capsule).accessibilityHidden(true)
                VStack(spacing: 8) {
                    ForEach(shown, id: \.category) { group in
                        HStack(spacing: 9) {
                            Glyph(icon: group.category.icon, size: 28)
                            Circle().fill(group.category.color).frame(width: 7, height: 7).accessibilityHidden(true)
                            Text(group.category.shortTitle).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(group.bytes.asSize).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            .foregroundStyle(Palette.ink)
            .frame(minHeight: 230, alignment: .top).card()
        }
        .buttonStyle(LiftStyle())
        .accessibilityHint("Abre Limpiar")
    }
}

/// Memoria, procesador y disco, con la actividad de los últimos minutos.
private struct HealthCard: View {
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("Estado del Mac").font(.headline)
                Spacer()
                LiveBadge()
            }
            Hairline()
            HStack(spacing: 8) {
                LiveMetric(icon: .cpu, title: "Procesador") { $0.cpu.asPercent }
                LiveMetric(icon: .memory, title: "Memoria") { $0.memory.fraction.asPercent }
                LiveMetric(icon: .layers, title: "Libre en disco") { $0.disk.free.asSize }
            }
            Hairline()
            HStack(spacing: 14) {
                Text("Actividad").font(.headline)
                Spacer()
                legend("Memoria", theme.rings[0])
                legend("Procesador", theme.rings[1])
            }
            LiveActivity().frame(minHeight: 62)
        }
        .frame(maxHeight: .infinity, alignment: .top).card()
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 14, height: 3)
            Text(title).font(.callout).foregroundStyle(.secondary)
        }
    }
}

private struct LiveBadge: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { PressureBadge(pressure: monitor.pressure) }
}

private struct LiveMetric: View {
    @Environment(Monitor.self) private var monitor
    let icon: BrisaIcon
    let title: String
    let value: (Monitor) -> String

    var body: some View {
        HStack(spacing: 10) {
            Glyph(icon: icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(value(monitor)).headline(19).lineLimit(1).minimumScaleFactor(0.8)
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct LiveActivity: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    var body: some View {
        ZStack {
            Sparkline(values: monitor.memoryHistory, color: theme.rings[0])
            Sparkline(values: monitor.cpuHistory, color: theme.rings[1])
        }
        .accessibilityHidden(true)
    }
}

private struct TopAppsCard: View {
    @Environment(Monitor.self) private var monitor
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 13) {
                Text("Lo que más gasta").font(.headline)
                ForEach(monitor.apps.prefix(4)) { app in
                    Hairline()
                    HStack(spacing: 8) {
                        Image(nsImage: app.icon).resizable().frame(width: 24, height: 24).accessibilityHidden(true)
                        Text(app.name).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(app.bytes.asMemory).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Palette.ink)
            .frame(maxHeight: .infinity).card()
        }
        .buttonStyle(LiftStyle())
        .accessibilityHint("Abre la lista de apps")
    }
}

struct PressureLabel: View {
    let pressure: MemorySnapshot.Pressure
    var body: some View {
        Label { Text(pressure.title) } icon: { Image(systemName: pressure.symbol).foregroundStyle(pressure.color) }
    }
}

struct PressureBadge: View {
    let pressure: MemorySnapshot.Pressure
    var body: some View { Badge(text: "Memoria: \(pressure.title.lowercased())", color: pressure.color) }
}

extension Double { var asPercent: String { formatted(.percent.precision(.fractionLength(0))) } }
