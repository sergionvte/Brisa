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
        /// Lo que se saltaría no suma.
        var bytes: Int64? {
            let known = rows.filter { $0.problem == nil }.compactMap(\.bytes)
            return known.isEmpty ? nil : known.reduce(0, +)
        }
    }
    struct Warning {
        let text: String
        let isDanger: Bool
    }

    let id = UUID()
    let text: PreviewText
    /// Los que tienen riesgo, primero.
    let groups: [Group]
    /// Si existe, hay que aceptarlo para continuar.
    var warning: Warning?
    /// Recibe ya filtrado lo que se saltaría: hace exactamente lo que se ha mostrado.
    let perform: @MainActor () -> Void

    var skipped: Int { groups.flatMap(\.rows).count { $0.problem != nil } }
    var isEmpty: Bool { groups.flatMap(\.rows).allSatisfy { $0.problem != nil } }

    init(text: PreviewText, groups: [Group], warning: Warning? = nil, perform: @escaping @MainActor () -> Void) {
        (self.text, self.warning, self.perform) = (text, warning, perform)
        self.groups = groups.filter { !$0.rows.isEmpty }
    }
}

struct PreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let preview: Preview
    @State private var expanded: Set<UUID>
    @State private var accepted = false

    init(preview: Preview) {
        self.preview = preview
        _expanded = State(initialValue: Set(preview.groups.filter { $0.isRisky || preview.groups.count == 1 || $0.rows.count <= 8 }.map(\.id)))
    }

    var body: some View {
        let isDanger = preview.warning?.isDanger == true
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(preview.text.title).headline(.title)
                Text(preview.text.line).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                if preview.skipped > 0 {
                    HStack(spacing: 4) {
                        CautionIcon()
                        Text(counted(preview.skipped, String(localized: "se saltará"), String(localized: "se saltarán")))
                    }
                    .padding(.top, 4)
                }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(preview.groups) { group in
                        header(group)
                        if expanded.contains(group.id) { ForEach(group.rows) { row($0) } }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity)
            if let warning = preview.warning {
                Notice(isDanger: isDanger) { Toggle(warning.text, isOn: $accepted) }
            }
            SheetButtons(action: preview.text.action, isDanger: isDanger, isDisabled: preview.isEmpty || (preview.warning != nil && !accepted)) {
                dismiss()
                preview.perform()
            }
        }
        .sheetSurface()
    }

    @ViewBuilder private func header(_ group: Preview.Group) -> some View {
        let title = "\(group.title) · \(group.rows.count)"
        if group.isRisky {
            HStack(spacing: 12) {
                Image(systemName: group.symbol).foregroundStyle(Palette.danger).accessibilityHidden(true)
                Text(title).lettering(.strong)
                Spacer(minLength: 0)
                if let bytes = group.bytes { Text(bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted) }
            }
            .padding(.trailing, 28).row()
        } else {
            DisclosureRow(title: title, value: group.bytes?.asSize, isExpanded: $expanded.has(group.id)) {
                Image(systemName: group.symbol).accessibilityHidden(true)
            }
        }
    }

    private func row(_ row: Preview.Row) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).lineLimit(1).truncationMode(.middle).strikethrough(row.problem != nil)
                if let problem = row.problem { Text("Se saltará. \(problem)").foregroundStyle(Palette.muted) } else if !row.detail.isEmpty {
                    Text(row.detail).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if let bytes = row.bytes { Text(bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted) }
        }
        .padding(.leading, 28).padding(.trailing, 28).row(minHeight: row.detail.isEmpty && row.problem == nil ? 44 : 52)
        .accessibilityElement(children: .combine)
    }
}

/// Pie de las hojas: Escape cancela e Intro nunca confirma algo irreversible.
struct SheetButtons: View {
    @Environment(\.dismiss) private var dismiss
    let action: String
    var isDanger = false
    let isDisabled: Bool
    let perform: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            Button("Cancelar", role: .cancel) { dismiss() }.buttonStyle(.pill).keyboardShortcut(.cancelAction)
            Button(action, action: perform).buttonStyle(PillStyle(kind: isDanger ? .danger : .primary))
                .keyboardShortcut(isDanger ? nil : .defaultAction).disabled(isDisabled)
        }
        .controlSize(.large)
    }
}
