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
                    .task(id: model.opensPreview) { await openPreview() }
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

    /// Se llega desde la barra de menús; si aún está mirando el Mac, espera a que acabe.
    private func openPreview() async {
        guard model.opensPreview else { return }
        while model.isWorking || !model.hasScanned {
            try? await Task.sleep(for: .milliseconds(100))
            if Task.isCancelled { return }
        }
        preview = await model.preview(model.split.ready)
        model.opensPreview = false
    }

    private func openClean(showsReview: Bool) {
        model.opensReview = showsReview
        cleanTab = .system
        section = .clean
    }
}

private struct Hero: View {
    @Environment(AppModel.self) private var model
    let preview: () -> Void
    /// Con `true`, Limpiar se abre en «Revísalo antes».
    let choose: (Bool) -> Void

    var body: some View {
        HStack(spacing: 24) {
            message.frame(maxWidth: .infinity, alignment: .leading)
            DiskRing(reclaimable: model.report != nil || !model.hasScanned ? 0 : model.isWorthCleaning ? model.suggestedBytes : isReviewWorthIt ? model.split.review.bytes : 0)
        }
    }

    /// Poco que limpiar sin pensar, pero mucho que quizá sobre: es lo que hay que ofrecer.
    private var isReviewWorthIt: Bool { !model.isWorthCleaning && model.split.review.bytes >= 1_000_000_000 }

    private var message: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let report = model.report { result(report) } else if !model.hasScanned {
                titles(String(localized: "Mirando tu Mac…"), String(localized: "Solo mira, no toca nada."))
                ProgressView().controlSize(.small).frame(height: 36)
            } else { found }
        }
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
        if isWorthIt {
            titles(String(localized: "Puedes liberar \(model.suggestedBytes.asSize)"), String(localized: "Son archivos que tu Mac ya no necesita."))
        } else if isReviewWorthIt {
            titles(String(localized: "Puedes liberar hasta \(others.asSize)"), String(localized: "Tú eliges qué se borra."))
        } else {
            titles(String(localized: "Tu Mac está al día"), String(localized: "No hay nada importante que limpiar."))
        }
        VStack(alignment: .leading, spacing: 14) {
            if isWorthIt {
                HStack(spacing: 16) {
                    Button("Liberar espacio", action: preview).buttonStyle(.primaryPill).disabled(model.isWorking)
                    if model.isWorking { ProgressView().controlSize(.small) }
                }
                .controlSize(.large)
            }
            if isReviewWorthIt { Button("Elegir qué borrar") { choose(true) }.buttonStyle(.primaryPill) } else if others > 0 { link(String(localized: "Hay otros \(others.asSize) que puedes revisar")) { choose(true) } } else { link(String(localized: "Ver detalles")) { choose(false) } }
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

/// Memoria y procesador; el disco va arriba, junto a lo que se puede liberar. Cada medidor es una vista aparte: al cambiar un número solo se redibuja él.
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

/// El disco: lo ocupado y, más claro, lo que se puede recuperar. Al limpiar, el arco se encoge.
private struct DiskRing: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Lo que ofrece el titular de al lado.
    let reclaimable: Int64

    var body: some View {
        let disk = monitor.disk, used = min(max(disk.fraction, 0), 1)
        let share = min(Double(reclaimable) / Double(max(disk.total, 1)), used), free = disk.free.asSize
        ZStack {
            Circle().stroke(theme.card, lineWidth: 14)
            arc(0, used).stroke(theme.accent.opacity(0.4), style: .init(lineWidth: 14, lineCap: .round))
            arc(0, used - share).stroke(theme.accent, style: .init(lineWidth: 14, lineCap: .round))
            VStack(spacing: 2) {
                Text(free).font(.system(size: 20, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
                Text("libres").foregroundStyle(Palette.soft)
            }
        }
        .padding(7).frame(width: 148, height: 148)
        .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: disk).animation(reduceMotion ? nil : .smooth(duration: 0.6), value: reclaimable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(String(localized: "\(free) libres")), \(String(localized: "Disco ocupado: \(disk.fraction.asPercent)").uncapitalized)")
    }

    private func arc(_ from: Double, _ to: Double) -> some Shape { Circle().trim(from: from, to: to).rotation(.degrees(-90)) }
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
