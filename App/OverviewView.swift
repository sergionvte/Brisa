import SwiftUI

struct OverviewView: View {
    @Environment(\.theme) private var theme
    @AppStorage("cleanTab") private var cleanTab = CleanTab.system
    @AppStorage("appsTab") private var appsTab = AppsTab.open
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @Binding var section: AppSection

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Hero { cleanTab = .system; section = .clean }
                HStack(spacing: 14) {
                    MemoryCard()
                    CPUCard()
                    TopAppsCard { appsTab = .open; section = .apps }
                }
                .frame(height: 190)
                HStack(spacing: 14) {
                    tile("Cerrar apps", "Libera memoria", .closeApp, theme.rings[0]) { appsTab = .open; section = .apps }
                    tile("Organizar", "Descargas, Escritorio…", .organize, theme.rings[2]) { section = .organize }
                    tile("Desinstalar", "Sin dejar restos", .uninstall, CleanupCategory.trash.color) { appsTab = .installed; section = .apps }
                    if isDeveloper {
                        tile("Desarrollo", "Lo que se recrea", .code, theme.rings[1]) { cleanTab = .development; section = .clean }
                    }
                }
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func tile(_ title: String, _ caption: String, _ icon: BrisaIcon, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Glyph(icon: icon, color: color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.headline)
                    Text(caption).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .card(padding: 16)
        }
        .buttonStyle(LiftStyle())
    }
}

/// Realce al pasar el ratón y al pulsar.
struct LiftStyle: ButtonStyle {
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.04 : isHovering ? 0.05 : 0)
            .contentShape(.rect(cornerRadius: 20))
            .onHover { isHovering = $0 }
    }
}

// Cada medidor es una vista aparte: al cambiar un número solo se redibuja él.

private struct Hero: View {
    @Environment(AppModel.self) private var model
    let review: () -> Void
    /// Por debajo de esto no compensa molestar.
    private var isWorthIt: Bool { model.suggestedBytes >= 50_000_000 }

    var body: some View {
        HStack(spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                Group {
                    if !model.hasScanned { Text("Mirando tu Mac…") }
                    else if isWorthIt { Text("\(model.suggestedBytes.asSize)\npara limpiar") }
                    else { Text("Tu Mac\nestá al día") }
                }
                .font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit()
                Text(!model.hasScanned || isWorthIt ? "Archivos que tu Mac ya no necesita. Verás la lista antes de tocar nada." : "No hay nada importante que limpiar ahora mismo.")
                    .font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(isWorthIt ? "Revisar" : "Ver detalles", systemImage: "sparkles", action: review).buttonStyle(.glassProminent)
                    Button("Analizar", systemImage: "arrow.clockwise") { Task { await model.scan() } }.buttonStyle(.glass).tint(.clear).disabled(model.isWorking)
                    if model.isWorking { ProgressView().controlSize(.small) }
                }
                .controlSize(.extraLarge).padding(.top, 6)
            }
            Spacer(minLength: 0)
            DiskOrb()
        }
        .padding(.horizontal, 6).padding(.vertical, 8)
    }
}

private struct DiskOrb: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme

    var body: some View {
        let disk = monitor.disk
        ZStack {
            Ring(value: disk.fraction, color: theme.accent, width: 13)
            Orb(color: theme.accent, second: theme.rings[1]).padding(24)
            VStack(spacing: 0) {
                Text(disk.free.asSize).font(.system(size: 25, weight: .bold, design: .rounded)).monospacedDigit()
                Text("libres en disco").font(.callout.weight(.medium)).opacity(0.9)
            }
            .foregroundStyle(.white)
        }
        .frame(width: 220, height: 220)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Disco")
        .accessibilityValue("\(disk.fraction.asPercent) usado, \(disk.free.asSize) libres")
    }
}

/// Esfera de cristal, dibujada solo con degradados.
struct Orb: View {
    let color: Color
    let second: Color
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [color.mix(with: .white, by: 0.18), color.mix(with: second, by: 0.35).mix(with: .black, by: 0.22), second.mix(with: .black, by: 0.5)],
                                 center: .init(x: 0.35, y: 0.25), startRadius: 4, endRadius: 150))
            .overlay {
                Circle().fill(EllipticalGradient(colors: [.white.opacity(0.55), .white.opacity(0)], center: .init(x: 0.5, y: 0.06), startRadiusFraction: 0, endRadiusFraction: 0.42))
            }
            .overlay { Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.05), .white.opacity(0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5) }
            .clipShape(.circle)
    }
}

private struct MeterCard<Detail: View>: View {
    let title: String
    let icon: BrisaIcon
    let color: Color
    let value: Double
    let history: [Double]
    @ViewBuilder var detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label { Text(title) } icon: { IconView(icon: icon).foregroundStyle(color) }.font(.headline)
            Text(value.asPercent).font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit()
            detail.font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 0)
            Sparkline(values: history, color: color).frame(height: 44)
        }
        .frame(maxHeight: .infinity).card(padding: 16)
        .accessibilityElement(children: .combine)
    }
}

private struct MemoryCard: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    var body: some View {
        MeterCard(title: "Memoria", icon: .memory, color: theme.rings[0], value: monitor.memory.fraction, history: monitor.memoryHistory) {
            PressureLabel(pressure: monitor.pressure)
        }
    }
}

private struct CPUCard: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    var body: some View {
        MeterCard(title: "Procesador", icon: .cpu, color: theme.rings[1], value: monitor.cpu, history: monitor.cpuHistory) { Text("En uso ahora") }
    }
}

private struct TopAppsCard: View {
    @Environment(Monitor.self) private var monitor
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Lo que más gasta").font(.headline)
                ForEach(monitor.apps.prefix(3)) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: app.icon).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                        Text(app.name).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(app.bytes.asMemory).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity).card(padding: 16)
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

extension Double { var asPercent: String { formatted(.percent.precision(.fractionLength(0))) } }
