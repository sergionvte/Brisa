import SwiftUI

struct CleanupView: View {
    @Environment(AppModel.self) private var model
    @State private var expandedReady: Set<CleanupCategory> = []
    @State private var expandedReview: Set<CleanupCategory> = []
    @State private var showsBlocked = false
    /// Con la ventana estrecha las medidas no caben.
    @State private var isWide = false

    @AccessibilityFocusState private var isReviewFocused: Bool

    var body: some View {
        let selection = Binding { model.selection } set: { model.select($0) }
        let split = model.split, hasChoices = !split.ready.isEmpty || !split.review.isEmpty
        HStack(spacing: 0) {
            ScrollViewReader { scroller in
                Page {
                    let isClean = model.hasScanned && !hasChoices
                    PageHeader(title: !model.hasScanned ? String(localized: "Mirando tu Mac…") : isClean ? String(localized: "Todo limpio") : String(localized: "Elige qué limpiar"),
                               line: isClean ? String(localized: "No hay nada que limpiar ahora mismo.") : nil, isBusy: !model.hasScanned) {
                        HeaderTools(isDisabled: model.isWorking) { Task { await model.scan() } } tabs: { CleanTabs() }
                    }
                } content: {
                    if hasChoices { CleanWarning() }
                    if !split.ready.isEmpty {
                        Block(String(localized: "Listo para limpiar"), value: split.ready.bytes.asSize, isOverRows: true) {
                            LazyVStack(spacing: 0) { CategoryRows(items: split.ready, selection: selection, expanded: $expandedReady, showsShare: isWide) }.rowsCard()
                        }
                    }
                    if !split.review.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            BlockTitle(title: String(localized: "Revísalo antes"), value: split.review.bytes.asSize, isCaution: true, isOverRows: true)
                                .accessibilityFocused($isReviewFocused)
                            LazyVStack(spacing: 0) {
                                CategoryRows(items: split.review, selection: selection, expanded: $expandedReview, isReview: true, showsShare: isWide)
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
                // También si se pide desde el panel con Limpiar ya delante.
                .task(id: model.opensReview) {
                    // Se llega desde el aviso de Inicio: baja hasta el bloque del que hablaba.
                    guard model.opensReview else { return }
                    model.opensReview = false
                    scroller.scrollTo(Self.review, anchor: .top)
                    isReviewFocused = true
                }
            }
            .disabled(model.isWorking && model.hasScanned)
            // Siempre a la vista: si apareciera y desapareciera, las pestañas saltarían de sitio.
            PlanColumn(plan: CleanupPlan(items: model.selectedItems), hint: hasChoices ? String(localized: "Marca lo que quieras limpiar") : "", report: model.report, stopped: model.stopped,
                       isWorking: model.isWorking && model.hasScanned, dismiss: model.dismissReport) { Task { await model.cleanSelection() } }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 800 } action: { isWide = $0 }
        .onChange(of: model.stopped) { if !model.stopped.isEmpty { showsBlocked = true } }
    }

    private static let review = "review"

    @ViewBuilder private func blockedRows(_ items: [CleanupItem]) -> some View {
        DisclosureRow(title: String(localized: "\(items.bytes.asSize) no se pueden limpiar ahora"), isMuted: true, isExpanded: $showsBlocked)
        if showsBlocked {
            ForEach(items) { item in
                HStack(spacing: 0) {
                    let app = model.blocker(of: item), isStubborn = app != nil && app?.processIdentifier == model.stubborn
                    ItemRow(name: item.name, detail: isStubborn ? String(localized: "Sigue abierta. Quizá te pide que guardes.") : item.blockedReason, isCaution: isStubborn, bytes: item.bytes, url: item.url)
                    if let app {
                        let name = app.localizedName ?? item.name
                        Button("Cerrar \(name)") { Task { await model.quit(app) } }.buttonStyle(.pill).fixedSize().padding(.trailing, 8)
                    }
                }
            }
        }
    }

    private var accessRow: some View {
        HStack(spacing: 16) {
            Text("Brisa no puede ver la papelera ni algunos archivos. Si quieres, actívala en Acceso total al disco y vuelve a abrir Brisa.").foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Dar acceso…") { openPrivacySettings("Privacy_AllFiles") }
                .buttonStyle(.pill).fixedSize()
        }
    }
}

/// Siempre a la vista: no se cierra ni se aprende a ignorar en una ventana aparte.
private struct CleanWarning: View {
    var body: some View {
        ColumnBox {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                CautionIcon()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Procede con precaución").lettering(.strong)
                    Text("Cada grupo dice si se puede recuperar. Lo que no, se borra para siempre. Si dudas de algo, no lo marques.")
                }
            }
            .accessibilityElement(children: .combine)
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
    var isReview = false
    var showsShare = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let groups = Dictionary(grouping: items, by: \.category)
        let categories = CleanupCategory.allCases.filter { groups[$0] != nil }, largest = groups.values.map(\.bytes).max() ?? 0
        ForEach(categories) { category in
            let items = groups[category] ?? []
            DisclosureRow(title: category.title(isReview: isReview), value: items.bytes.asSize, note: category.note(isReview: isReview), isRecoverable: items.allSatisfy(\.isRecoverable),
                          share: showsShare ? Share(value: Double(items.bytes) / Double(max(largest, 1)), isReview: isReview) : nil, isExpanded: $expanded.has(category)) {
                GroupCheckbox(title: String(localized: "Marcar \(category.title(isReview: isReview))"), ids: Set(items.map(\.id)), selection: $selection)
            } lead: {
                IconView(icon: category.icon, size: 20).frame(width: 28).accessibilityHidden(true)
            }
            .transition(Wind.leaving(categories.firstIndex(of: category) ?? 0, isAsked: model.isCleaning))
            if expanded.contains(category) {
                ForEach(items) { ItemRow(name: $0.name, detail: $0.detail, bytes: $0.bytes, url: $0.url, isOn: $selection.has($0.id), showsFinder: category == .orphans) }
            }
        }
    }
}
