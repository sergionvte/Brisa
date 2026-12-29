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
        enum Mark: Equatable { case loss, trash, renewable, folder, category(BrisaIcon) }
        let id = UUID()
        let title: String
        let mark: Mark
        let rows: [Row]
        /// Lo que se pierde sin remedio: siempre a la vista.
        var isRisky: Bool { mark == .loss }
        var isSummary: Bool { if case .category = mark { true } else { false } }
        /// Pocos elementos, algo que se saltará o, al ordenar, algo que cambia de nombre: se ve sin buscarlo.
        /// Los tipos de archivo empiezan plegados: basta con cuánto ocupa cada uno.
        var opensAlone: Bool { isRisky || rows.count <= 8 && !isSummary || rows.contains { $0.problem != nil || mark == .folder && !$0.detail.isEmpty } }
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

    /// Algo no pasa por la papelera.
    var isFinal: Bool { groups.contains { $0.isRisky || $0.isSummary } }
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
    /// La hoja mide lo que su lista, hasta un tope: con dos filas no queda medio vacía.
    @State private var listHeight: CGFloat = 0

    init(preview: Preview) {
        self.preview = preview
        _expanded = State(initialValue: Set(preview.groups.filter { $0.opensAlone }.map(\.id)))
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
                        if expanded.contains(group.id) { ForEach(group.rows) { row($0, leading: group.mark == .folder ? 38 : group.isSummary ? 40 : 32) } }
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
            }
            // El margen de las filas queda fuera: sus iconos se alinean con el titular.
            .scrollBounceBehavior(.basedOnSize).frame(height: min(max(listHeight, 44), 380)).padding(.horizontal, -8)
            if let warning = preview.warning {
                Notice(isDanger: isDanger) { Toggle(warning.text, isOn: $accepted) }
            }
            SheetButtons(action: preview.text.action, isDanger: isDanger, isFinal: preview.isFinal, isDisabled: preview.isEmpty || (preview.warning != nil && !accepted)) {
                dismiss()
                preview.perform()
            }
        }
        .sheetSurface(height: nil)
    }

    /// A la derecha, el tamaño; al ordenar, cuántos van a esa carpeta.
    @ViewBuilder private func header(_ group: Preview.Group) -> some View {
        let isFolder = group.mark == .folder, title = isFolder || group.isSummary ? group.title : "\(group.title) · \(group.rows.count)"
        if group.isRisky {
            HStack(spacing: 12) {
                mark(group.mark)
                Text(title).lettering(.strong)
                Spacer(minLength: 0)
                if let bytes = group.bytes { Text(bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted) }
            }
            .padding(.trailing, 28).row().accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        } else {
            DisclosureRow(title: title, value: isFolder ? "\(group.rows.count)" : group.bytes?.asSize, isExpanded: $expanded.has(group.id)) { mark(group.mark) }
        }
    }

    @ViewBuilder private func mark(_ mark: Preview.Group.Mark) -> some View {
        switch mark {
        case .folder: FolderGlyph()
        case .category(let icon): Glyph(icon: icon, size: 28)
        case .trash: IconView(icon: .trash, size: 20)
        case .loss: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.danger).frame(width: 20).accessibilityHidden(true)
        case .renewable: Image(systemName: "arrow.clockwise").frame(width: 20).accessibilityHidden(true)
        }
    }

    private func row(_ row: Preview.Row, leading: CGFloat) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).lineLimit(1).truncationMode(.middle).strikethrough(row.problem != nil)
                if let problem = row.problem { CautionLine(text: String(localized: "Se saltará. \(problem)")) } else if !row.detail.isEmpty {
                    Text(row.detail).lettering(.caption).foregroundStyle(Palette.muted).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if let bytes = row.bytes { Text(bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted) }
        }
        .padding(.leading, leading).padding(.trailing, 28).row(minHeight: row.detail.isEmpty && row.problem == nil ? 36 : 46)
        .accessibilityElement(children: .combine)
    }
}

/// Pie de las hojas: Escape cancela e Intro nunca confirma algo irreversible.
struct SheetButtons: View {
    @Environment(\.dismiss) private var dismiss
    let action: String
    var isDanger = false
    /// No se puede deshacer: hay que pulsar el botón.
    var isFinal = false
    let isDisabled: Bool
    let perform: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            Button("Cancelar", role: .cancel) { dismiss() }.buttonStyle(.pill).keyboardShortcut(.cancelAction)
            Button(action, action: perform).buttonStyle(PillStyle(kind: isDanger ? .danger : .primary))
                .keyboardShortcut(isDanger || isFinal ? nil : .defaultAction).disabled(isDisabled)
        }
        .controlSize(.large)
    }
}
