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
                StatusCard {
                    appsTab = .open
                    section = .apps
                }
            }
            .pageWidth().padding(.top, 24).padding(.bottom, 24)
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
        VStack(alignment: .leading, spacing: 24) {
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
        VStack(alignment: .leading, spacing: 16) {
            Button("Hecho") { model.dismissReport() }.buttonStyle(.primaryPill)
            if !report.failures.isEmpty { link(String(localized: "\(report.failures.count) sin limpiar")) { choose(false) } }
        }
    }

    @ViewBuilder private var found: some View {
        let isWorthIt = model.isWorthCleaning, others = model.split.review.bytes
        titles(isWorthIt ? String(localized: "Puedes recuperar \(model.suggestedBytes.asSize)") : String(localized: "Tu Mac está al día"),
               isWorthIt ? String(localized: "Son archivos que tu Mac ya no necesita.") : String(localized: "No hay nada importante que limpiar."))
        VStack(alignment: .leading, spacing: 16) {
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

/// Disco, memoria y procesador. Cada medidor es una vista aparte: al cambiar un número solo se redibuja él.
private struct StatusCard: View {
    let showApps: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Estado").lettering(.section).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Ver apps", action: showApps).buttonStyle(.pill)
            }
            HStack(spacing: 16) {
                DiskRing()
                MemoryRing()
                CPURing()
            }
        }
        // Fijo: medir el contenido en cada lectura gasta procesador.
        .frame(height: 188, alignment: .top).card()
    }
}

private struct DiskRing: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Dial(title: String(localized: "Disco"), value: monitor.disk.fraction, detail: String(localized: "\(monitor.disk.free.asSize) libres")) }
}

private struct MemoryRing: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        let isTight = monitor.pressure != .normal
        Dial(title: String(localized: "Memoria"), value: monitor.memory.fraction, detail: isTight ? monitor.pressure.title : nil, isCaution: isTight)
    }
}

private struct CPURing: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Dial(title: String(localized: "Procesador"), value: monitor.cpu) }
}

private struct Dial: View {
    @Environment(\.theme) private var theme
    let title: String
    let value: Double
    var detail: String?
    var isCaution = false

    var body: some View {
        VStack(spacing: 12) {
            Ring(value: value, color: theme.accent, track: theme.track).frame(width: 96, height: 96)
                .overlay { Text(value.asPercent).lettering(.section) }
            VStack(spacing: 4) {
                Text(title).lettering(.strong)
                // El hueco se reserva siempre: la tarjeta no cambia al cambiar la memoria.
                HStack(spacing: 4) {
                    if isCaution { CautionIcon() }
                    Text(detail ?? " ").monospacedDigit().foregroundStyle(isCaution ? Palette.ink : Palette.muted)
                }
                .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 144, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, value.asPercent, detail?.uncapitalized].compactMap(\.self).joined(separator: ", "))
    }
}
