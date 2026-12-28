import SwiftUI

struct CleanupView: View {
    @Environment(AppModel.self) private var model
    @State private var preview: Preview?
    @State private var expandedReady: Set<CleanupCategory> = []
    @State private var expandedReview: Set<CleanupCategory> = []
    @State private var showsBlocked = false

    @AccessibilityFocusState private var isReviewFocused: Bool

    var body: some View {
        @Bindable var model = model
        let split = model.split, hasChoices = !split.ready.isEmpty || !split.review.isEmpty
        ScrollViewReader { scroller in
            Page {
                if !model.hasScanned { PageHeader(title: String(localized: "Mirando tu Mac…"), isBusy: true) } else if hasChoices { PageHeader(title: String(localized: "Elige qué limpiar")) } else {
                    PageHeader(title: String(localized: "Todo limpio"), line: String(localized: "No hay nada que limpiar ahora mismo."))
                }
            } content: {
                if let report = model.report { ReportCard(report: report) }
                if !split.ready.isEmpty {
                    Block(String(localized: "Listo para limpiar"), value: split.ready.bytes.asSize, isOverRows: true) {
                        LazyVStack(spacing: 0) { CategoryRows(items: split.ready, selection: $model.selection, expanded: $expandedReady) }.rowsCard()
                    }
                }
                if !split.review.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        BlockTitle(title: String(localized: "Revísalo antes"), value: split.review.bytes.asSize, isCaution: true, isOverRows: true)
                            .accessibilityFocused($isReviewFocused)
                        LazyVStack(spacing: 0) {
                            CategoryRows(items: split.review, selection: $model.selection, expanded: $expandedReview, showsWarnings: true)
                            if !split.blocked.isEmpty { blockedRows(split.blocked) }
                        }
                        .rowsCard()
                    }
                    .id(Self.review)
                } else if !split.blocked.isEmpty {
                    LazyVStack(spacing: 0) { blockedRows(split.blocked) }.rowsCard()
                }
                if model.hasScanned && !model.hasFullDiskAccess { accessRow }
            }
            .task {
                // Se llega desde el aviso de Inicio: baja hasta el bloque del que hablaba.
                guard model.opensReview else { return }
                model.opensReview = false
                scroller.scrollTo(Self.review, anchor: .top)
                isReviewFocused = true
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.hasScanned && hasChoices {
                ActionBar(summary: model.selection.isEmpty ? String(localized: "Marca lo que quieras limpiar") : String(localized: "\(model.selectedItems.bytes.asSize) marcados"),
                          isWorking: model.isWorking, isEnabled: !model.selection.isEmpty) {
                    Task { preview = await model.preview(model.selectedItems) }
                }
            }
        }
        .refreshButton(isDisabled: model.isWorking) { Task { await model.scan() } }
        .sheet(item: $preview) { PreviewSheet(preview: $0).themed() }
    }

    private static let review = "review"

    @ViewBuilder private func blockedRows(_ items: [CleanupItem]) -> some View {
        DisclosureRow(title: String(localized: "\(items.bytes.asSize) no se pueden limpiar ahora"), isMuted: true, isExpanded: $showsBlocked)
        if showsBlocked {
            ForEach(items) { ItemRow(name: $0.name, detail: $0.blockedReason, bytes: $0.bytes, url: $0.url) }
        }
    }

    private var accessRow: some View {
        HStack(spacing: 16) {
            Text("Brisa no puede ver la papelera ni algunos archivos. Es opcional.").foregroundStyle(Palette.soft)
            Spacer(minLength: 0)
            Button("Dar acceso…") { openPrivacySettings("Privacy_AllFiles") }
                .buttonStyle(.pill).help("Actívala en Acceso total al disco y vuelve a abrirla.")
        }
    }
}

private extension CleanupItem {
    var url: URL? { if case .file(let url) = target { url } else { nil } }
}

/// Las categorías de una tarjeta. Su casilla solo afecta a los elementos de esa tarjeta.
private struct CategoryRows: View {
    let items: [CleanupItem]
    @Binding var selection: Set<CleanupItem.ID>
    @Binding var expanded: Set<CleanupCategory>
    var showsWarnings = false

    var body: some View {
        let groups = Dictionary(grouping: items, by: \.category)
        ForEach(CleanupCategory.allCases.filter { groups[$0] != nil }) { category in
            let items = groups[category] ?? []
            DisclosureRow(title: category.title, value: items.bytes.asSize, isExpanded: $expanded.has(category)) {
                GroupCheckbox(title: String(localized: "Marcar \(category.title)"), ids: Set(items.map(\.id)), selection: $selection)
            } lead: {
                Glyph(icon: category.icon, size: 28)
            }
            // A la vista sin desplegar: se lee antes de marcar.
            if showsWarnings, let warning = category.loss ?? category.caution {
                Notice(warning, isDanger: category.loss != nil).inRow()
            }
            if expanded.contains(category) {
                if !showsWarnings || category.loss == nil {
                    Text(category.note).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 36).padding(.trailing, 8).padding(.bottom, 4)
                }
                ForEach(items) { ItemRow(name: $0.name, detail: $0.detail, bytes: $0.bytes, url: $0.url, isOn: $selection.has($0.id)) }
            }
        }
    }
}

/// El mismo resultado que enseña Inicio; se cierra en los dos sitios a la vez.
private struct ReportCard: View {
    @Environment(AppModel.self) private var model
    @State private var showsFailures = false
    let report: CleanupReport

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(report.title).headline(.section)
                    if let line = report.line { Text(line).foregroundStyle(Palette.muted) }
                }
                Spacer(minLength: 12)
                Button("Cerrar aviso", systemImage: "xmark") { model.dismissReport() }.buttonStyle(IconStyle()).help("Cerrar aviso")
            }
            .padding(8)
            if !report.failures.isEmpty {
                DisclosureRow(title: String(localized: "\(report.failures.count) sin limpiar"), isExpanded: $showsFailures)
                if showsFailures {
                    ForEach(report.failures, id: \.self) { failure in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(failure.name).lineLimit(1).truncationMode(.middle)
                            Text(failure.message).foregroundStyle(Palette.muted)
                        }
                        .row(minHeight: 46).accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .rowsCard()
    }
}
