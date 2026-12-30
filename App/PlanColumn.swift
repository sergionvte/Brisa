import SwiftUI

/// «Qué va a pasar», siempre a la vista al lado de lo que se marca. Sustituye a la hoja de vista previa al limpiar.
struct PlanColumn: View {
    /// Nulo sin nada marcado.
    let plan: CleanupPlan?
    let hint: String
    /// Lo último que se hizo; se enseña hasta cerrarlo o marcar otra cosa.
    let report: CleanupReport?
    /// Lo que el simulacro ha parado: no se ha tocado nada y ya no está marcado.
    let stopped: [CleanupReport.Failure]
    let isWorking: Bool
    let dismiss: () -> Void
    let perform: () -> Void
    /// Vale para lo que se leyó al aceptar: si cambia, hay que aceptar otra vez.
    @State private var accepted: [CleanupPlan.Risk] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var finish: Double

    init(plan: CleanupPlan?, hint: String, report: CleanupReport?, stopped: [CleanupReport.Failure], isWorking: Bool, dismiss: @escaping () -> Void, perform: @escaping () -> Void) {
        (self.plan, self.hint, self.report, self.stopped, self.isWorking, self.dismiss, self.perform) = (plan, hint, report, stopped, isWorking, dismiss, perform)
        _finish = State(initialValue: report == nil ? 0 : 1)
    }

    var body: some View {
        SideColumn(title: String(localized: "Qué va a pasar"), showsTitle: report == nil, isWorking: isWorking) {
            if let report { result(report) } else { forecast }
        } footer: { footer }
        .onChange(of: report?.title) { _, title in
            FinishGust.advance($finish, isDone: title != nil, reduceMotion: reduceMotion)
            if let title { AccessibilityNotification.Announcement(title).post() }
        }
        .onChange(of: stopped) { if !stopped.isEmpty { AccessibilityNotification.Announcement(Self.stoppedText).post() } }
    }

    private static let stoppedText = String(localized: "No se ha borrado nada: algo ha cambiado y lo he desmarcado. Mira cómo queda y vuelve a pulsar.")

    @ViewBuilder private var forecast: some View {
        if !stopped.isEmpty {
            ColumnBox {
                Text(Self.stoppedText)
                FailureList(failures: stopped)
            }
        }
        if let plan {
            if let title = plan.title { Text(title).headline(.title) } else { DiskBar(freed: plan.freed) }
            if plan.freed == 0 { Text(plan.note).foregroundStyle(Palette.muted) }
            if !plan.lines.isEmpty {
                VStack(spacing: 8) {
                    ForEach(plan.lines, id: \.self) { line in
                        ColumnLine(label: line.label, value: line.bytes == 0 ? String(localized: "Nada") : line.bytes.asSize)
                    }
                }
            }
            ForEach(plan.risks, id: \.title) { risk in
                ColumnBox(isDanger: risk.isDanger) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(risk.isDanger ? Palette.danger : Palette.cautionIcon).accessibilityLabel("Atención")
                        Text(risk.title).lettering(.strong)
                        Spacer(minLength: 0)
                        Text(risk.bytes.asSize).lettering(.strong).fixedSize()
                    }
                    .accessibilityElement(children: .combine)
                    ForEach(risk.rows.prefix(Self.shown)) { row in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(row.name).lineLimit(1).truncationMode(.middle).help(row.name)
                                Spacer(minLength: 0)
                                Text(row.bytes.asSize).monospacedDigit().fixedSize()
                            }
                            if let detail = row.detail { Text(detail).lettering(.caption) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    // Entera está en la lista de al lado, desplegando su fila.
                    if risk.rows.count > Self.shown { Text("Y \(risk.rows.count - Self.shown) más, en la lista") }
                }
            }
            if plan.freed > 0 && !plan.isDanger { Text(plan.note).foregroundStyle(Palette.muted) }
        } else if stopped.isEmpty {
            Text("Nada se borra hasta que lo pulses.").foregroundStyle(Palette.muted)
        }
    }

    private static let shown = 8

    @ViewBuilder private func result(_ report: CleanupReport) -> some View {
        VStack(spacing: 6) {
            if report.freedBytes + report.trashedBytes > 0 { FinishGust(turn: finish).padding(.bottom, 14) }
            Text(report.title).headline(.title)
            if report.freedBytes > 0 { FreeNow() }
            if let line = report.line { Text(line).foregroundStyle(Palette.muted) }
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 36).padding(.bottom, 12)
        if !report.failures.isEmpty {
            ColumnBox {
                Text("\(report.failures.count) sin limpiar").lettering(.strong)
                FailureList(failures: report.failures)
            }
        }
    }

    /// Sin tecla Intro a propósito: borrar no tiene vuelta atrás y hay que pulsarlo.
    @ViewBuilder private var footer: some View {
        if report != nil {
            ColumnButton(String(localized: "Listo"), .secondary, action: dismiss)
        } else if let plan {
            let missing = plan.risks.filter { !accepted.contains($0) }
            ForEach(plan.risks, id: \.title) { risk in
                Toggle(isOn: Binding { accepted.contains(risk) } set: { isOn in
                    accepted.removeAll { $0.title == risk.title }
                    if isOn { accepted.append(risk) }
                }) { Text(risk.promise).fixedSize(horizontal: false, vertical: true) }
                .disabled(isWorking)
            }
            ColumnButton(plan.action, plan.isDanger ? .danger : .primary, action: perform).disabled(isWorking || !missing.isEmpty)
        } else if !hint.isEmpty {
            ColumnHint(text: hint)
        }
    }
}

/// Cómo quedaría el disco. Se ajusta una vez al marcar algo.
private struct DiskBar: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let freed: Int64

    var body: some View {
        let disk = monitor.disk, free = min(disk.free + freed, disk.total)
        let used = min(max(1 - Double(free) / Double(max(disk.total, 1)), 0), 1)
        VStack(spacing: 6) {
            GustMeter(value: used, isAnimated: true)
            HStack(spacing: 6) {
                Text("Ocupado").foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
                Text("\(free.asSize) libres").lettering(.strong).contentTransition(.numericText()).animation(reduceMotion ? nil : .smooth(duration: 0.45), value: free)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Quedarán \(free.asSize) libres")
    }
}

private struct FreeNow: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Text("Quedan \(monitor.disk.free.asSize) libres.").foregroundStyle(Palette.muted) }
}
