import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("cleanTab") private var cleanTab = CleanTab.system
    @AppStorage("appsTab") private var appsTab = AppsTab.open
    @Binding var section: AppSection
    @State private var preview: Preview?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Hero(preview: { Task { preview = await model.preview(model.split.ready) } }, choose: openClean)
                Folders { folder in
                    folder.chooseInWindow()
                    section = .organize
                }
                StatusCard {
                    appsTab = .open
                    section = .apps
                }
            }
            .pageWidth().padding(.top, 16).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .refreshButton(isDisabled: model.isWorking) { Task { await model.scan() } }
        .sheet(item: $preview) { PreviewSheet(preview: $0).themed() }
    }

    private func openClean(showsReview: Bool) {
        model.isReviewExpanded = showsReview
        cleanTab = .system
        section = .clean
    }
}

private struct Hero: View {
    @Environment(AppModel.self) private var model
    let preview: () -> Void
    /// Con `true`, Limpiar se abre con «Revísalo antes» desplegado.
    let choose: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let report = model.report { result(report) } else if !model.hasScanned {
                titles(String(localized: "Mirando tu Mac…"), String(localized: "Solo mira, no toca nada."))
                ProgressView().controlSize(.small).frame(height: 36)
            } else { found }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func titles(_ title: String, _ line: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).headline(.display)
            if let line { Text(line).foregroundStyle(Palette.soft) }
        }
    }

    @ViewBuilder private func result(_ report: CleanupReport) -> some View {
        titles(report.title, report.line)
        VStack(alignment: .leading, spacing: 14) {
            Button("Hecho") { model.dismissReport() }.buttonStyle(.primaryPill)
            if !report.failures.isEmpty { link(String(localized: "\(report.failures.count) sin limpiar")) { choose(false) } }
        }
    }

    @ViewBuilder private var found: some View {
        let isWorthIt = model.isWorthCleaning, others = model.split.review.bytes
        titles(isWorthIt ? String(localized: "Puedes recuperar \(model.suggestedBytes.asSize)") : String(localized: "Tu Mac está al día"),
               isWorthIt ? String(localized: "Son archivos que tu Mac ya no necesita.") : String(localized: "No hay nada importante que limpiar."))
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                if isWorthIt { Button("Vista previa", action: preview).buttonStyle(.primaryPill).disabled(model.isWorking) }
                Button(isWorthIt ? String(localized: "Elegir qué limpiar") : String(localized: "Ver detalles")) { choose(false) }.buttonStyle(.pill)
                if model.isWorking { ProgressView().controlSize(.small).padding(.leading, 8) }
            }
            .controlSize(.large)
            if others > 0 { link(String(localized: "Hay otros \(others.asSize) que conviene revisar antes")) { choose(true) } }
        }
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).monospacedDigit()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Palette.soft)
        }
        .buttonStyle(BareStyle())
    }
}

private struct Folders: View {
    let open: (KnownFolder) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FoldersTitle()
            HStack(spacing: 12) { ForEach(KnownFolder.quick) { folder in FolderButton(folder: folder, size: .home) { open(folder) } } }
                .disabled(OrganizerStore.shared.isWorking)
        }
    }
}

/// Memoria, procesador y disco. Cada medidor es una vista aparte: al cambiar un número solo se redibuja él.
private struct StatusCard: View {
    let showApps: () -> Void

    var body: some View {
        Block(String(localized: "Estado")) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    PressureLine()
                    Spacer(minLength: 0)
                    Button("Ver apps", action: showApps).buttonStyle(.pill)
                }
                HStack(alignment: .top, spacing: 24) {
                    MemoryMeter()
                    CPUMeter()
                    DiskMeter()
                }
            }
            // Fijo: medir el contenido en cada lectura gasta procesador.
            .frame(height: 118, alignment: .top).card()
        }
    }
}

private struct PressureLine: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        let pressure = monitor.pressure
        HStack(spacing: 8) {
            if pressure.isTight { CautionIcon(size: 15) }
            Text(pressure.headline).lettering(.strong)
            Text(pressure.advice).foregroundStyle(Palette.muted)
        }
        .lineLimit(1).accessibilityElement(children: .combine)
    }
}

private struct MemoryMeter: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    var body: some View {
        let value = monitor.memory.fraction.asPercent
        Meter(title: Text("\(figure(value)) Memoria"), spoken: "\(String(localized: "Memoria")), \(value), \(monitor.pressure.title.uncapitalized)") {
            Sparkline(values: monitor.memoryHistory, color: theme.accent)
        }
    }
}

private struct CPUMeter: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    var body: some View {
        let value = monitor.cpu.asPercent
        Meter(title: Text("\(figure(value)) Procesador"), spoken: "\(String(localized: "Procesador")), \(value)") {
            Sparkline(values: monitor.cpuHistory, color: theme.accent)
        }
    }
}

private struct DiskMeter: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    var body: some View {
        let free = monitor.disk.free.asSize, used = String(localized: "Disco ocupado: \(monitor.disk.fraction.asPercent)")
        Meter(title: Text("\(figure(free)) libres"), spoken: "\(String(localized: "\(free) libres")), \(used.uncapitalized)") {
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { proxy in Capsule().fill(theme.accent).frame(width: max(10, proxy.size.width * min(max(monitor.disk.fraction, 0), 1))) }
                    .frame(height: 10).background(theme.track, in: .capsule).contrastBorder(Capsule())
                Text(used).lettering(.caption).foregroundStyle(Palette.muted)
            }
        }
    }
}

private func figure(_ text: String) -> Text { Text(text).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.ink) }

/// La cifra, qué es y su dibujo. VoiceOver lo lee entero de una vez.
private struct Meter<Chart: View>: View {
    let title: Text
    let spoken: String
    @ViewBuilder let chart: Chart

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            title.monospacedDigit().foregroundStyle(Palette.muted).lineLimit(1).frame(height: 22)
            chart.frame(height: 40, alignment: .bottom)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }
}
