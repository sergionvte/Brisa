import SwiftUI

/// Resultado de un simulacro: lo que pasaría si se confirma. Nada se ha tocado todavía.
struct Preview: Identifiable {
    struct Row: Identifiable {
        let id = UUID()
        let name: String
        var detail = ""
        var bytes: Int64?
        /// Motivo por el que se saltaría.
        var problem: String?
    }
    struct Group: Identifiable {
        let id = UUID()
        let title: String
        let symbol: String
        var isRisky = false
        let rows: [Row]
    }

    let id = UUID()
    let summary: String
    let groups: [Group]
    /// Si existe, hay que aceptarlo para continuar.
    var warning: String?
    let action: String
    let perform: @MainActor () -> Void

    var skipped: Int { groups.flatMap(\.rows).count { $0.problem != nil } }
    var isEmpty: Bool { groups.flatMap(\.rows).allSatisfy { $0.problem != nil } }
}

struct PreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    let preview: Preview
    @State private var accepted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: "Vista previa", subtitle: "Es un simulacro: todavía no se ha tocado nada.", icon: .eye, color: theme.accent)
            Text(preview.summary).font(.headline).fixedSize(horizontal: false, vertical: true)
            if preview.skipped > 0 {
                Label("\(preview.skipped) se saltarían; el motivo está en la lista.", systemImage: "info.circle").foregroundStyle(.secondary)
            }
            List {
                ForEach(preview.groups.filter { !$0.rows.isEmpty }) { group in
                    Section { ForEach(group.rows) { row($0) } } header: {
                        Label { Text(group.title) } icon: { Image(systemName: group.symbol).foregroundStyle(group.isRisky ? .red : .secondary) }
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 10))
            if let warning = preview.warning { Toggle(warning, isOn: $accepted) }
            HStack {
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(preview.action, role: preview.warning == nil ? nil : .destructive) { dismiss(); preview.perform() }
                    .buttonStyle(.borderedProminent).disabled(preview.isEmpty || (preview.warning != nil && !accepted))
            }
        }
        .padding(24).frame(width: 580, height: 560)
    }

    private func row(_ row: Preview.Row) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name).lineLimit(1).truncationMode(.middle).strikethrough(row.problem != nil)
                if let text = row.problem.map({ "Se saltará. \($0)" }) ?? (row.detail.isEmpty ? nil : row.detail) {
                    Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer()
            if let bytes = row.bytes { Text(bytes.asSize).foregroundStyle(.secondary).monospacedDigit() }
        }
    }
}

/// Barra inferior común: qué hay marcado y el único botón que importa.
struct ActionBar: View {
    let summary: String
    var isWorking = false
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        HStack {
            Text(summary).font(.headline).monospacedDigit()
            Spacer()
            if isWorking { ProgressView().controlSize(.small) }
            Button("Vista previa", systemImage: "eye", action: action)
                .buttonStyle(.glassProminent).controlSize(.extraLarge).disabled(!isEnabled || isWorking)
        }
        .padding(.leading, 22).padding(.trailing, 10).padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 24).padding(.bottom, 16)
    }
}
