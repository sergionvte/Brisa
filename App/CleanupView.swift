import SwiftUI

struct CleanupView: View {
    @Environment(AppModel.self) private var model
    @State private var preview: Preview?
    @State private var expanded: Set<CleanupCategory> = []

    private var selectedBytes: Int64 { model.selectedItems.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(eyebrow: "Limpiar", title: model.hasScanned ? "\(model.items.reduce(0) { $0 + $1.bytes }.asSize) encontrados" : "Analizando…",
                           subtitle: "Lo seguro ya está marcado. Cada bloque es algo que ocupa espacio: púlsalo para añadirlo o quitarlo.")
                if let report = model.report { ReportCard(report: report) }
                if model.hasScanned && !model.hasFullDiskAccess { accessCard }
                TreemapView().frame(height: 250).padding(12).panel()
                ForEach(CleanupCategory.allCases.filter { category in model.items.contains { $0.category == category } }) { category in
                    CategoryCard(category: category, isExpanded: Binding { expanded.contains(category) } set: {
                        if $0 { expanded.insert(category) } else { expanded.remove(category) }
                    })
                }
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 24)
        }
        .overlay {
            if model.isWorking && !model.hasScanned { ProgressView("Analizando tu Mac…").controlSize(.large) }
        }
        .safeAreaInset(edge: .bottom) {
            ActionBar(summary: "\(counted(model.selection.count, "elemento", "elementos")), \(selectedBytes.asSize)", isWorking: model.isWorking,
                      isEnabled: !model.selection.isEmpty) { Task { preview = await model.preview(model.selectedItems) } }
        }
        .toolbar {
            Button("Analizar de nuevo", systemImage: "arrow.clockwise") { Task { await model.scan() } }.disabled(model.isWorking)
        }
        .sheet(item: $preview) { PreviewSheet(preview: $0) }
    }

    private var accessCard: some View {
        HStack {
            Label("macOS no deja a Brisa ver la papelera ni algunos archivos. Para incluirlos, actívala en Acceso total al disco y vuelve a abrirla. Es opcional.", systemImage: "lock.shield")
            Spacer()
            Button("Abrir Ajustes") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
            }
            .buttonStyle(.pill)
        }
        .card()
    }
}

private struct ReportCard: View {
    @Environment(AppModel.self) private var model
    let report: CleanupReport

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                if report.freedBytes > 0 {
                    Label("\(report.freedBytes.asSize) borrados", systemImage: "checkmark.circle.fill").font(.headline)
                }
                if report.trashedBytes > 0 {
                    Label("\(report.trashedBytes.asSize) en la papelera", systemImage: "trash").font(.headline)
                    Text("Seguirán ocupando disco hasta que la vacíes.").foregroundStyle(.secondary)
                }
                if !report.failures.isEmpty {
                    DisclosureGroup("\(report.failures.count) sin limpiar") {
                        ForEach(report.failures, id: \.self) { failure in
                            Text("\(failure.name): \(failure.message)").font(.callout).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            Spacer()
            Button("Cerrar aviso", systemImage: "xmark") { model.dismissReport() }.labelStyle(.iconOnly).buttonStyle(.borderless)
        }
        .card()
    }
}

private struct CategoryCard: View {
    @Environment(AppModel.self) private var model
    let category: CleanupCategory
    @Binding var isExpanded: Bool

    var body: some View {
        @Bindable var model = model
        let items = model.items.filter { $0.category == category }
        let available = Set(items.filter { $0.blockedReason == nil }.map(\.id))
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Toggle("Seleccionar \(category.title)", isOn: Binding { !available.isEmpty && available.isSubset(of: model.selection) } set: {
                    if $0 { model.selection.formUnion(available) } else { model.selection.subtract(available) }
                })
                .labelsHidden().disabled(available.isEmpty)
                Button { withAnimation(.snappy(duration: 0.25)) { isExpanded.toggle() } } label: {
                    HStack(spacing: 12) {
                        Glyph(icon: category.icon)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 7) {
                                Circle().fill(category.color).frame(width: 8, height: 8).accessibilityHidden(true)
                                Text(category.title).font(.headline)
                            }
                            Text(category.note).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(items.reduce(0) { $0 + $1.bytes }.asSize).headline(17)
                        Image(systemName: "chevron.right").rotationEffect(.degrees(isExpanded ? 90 : 0)).foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint(isExpanded ? "Oculta la lista" : "Muestra la lista")
            }
            if let caution = category.caution {
                Label { Text(caution) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                    .font(.callout).padding(.leading, 28)
            }
            if isExpanded {
                Hairline()
                LazyVStack(spacing: 8) {
                    ForEach(items) { item in
                        HStack {
                            Toggle(isOn: Binding { model.selection.contains(item.id) } set: {
                                if $0 { model.selection.insert(item.id) } else { model.selection.remove(item.id) }
                            }) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name).lineLimit(1).truncationMode(.middle)
                                    Text(item.blockedReason ?? item.detail).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .disabled(item.blockedReason != nil)
                            Spacer()
                            Text(item.bytes.asSize).foregroundStyle(.secondary).monospacedDigit()
                            if case .file(let url) = item.target {
                                Button("Mostrar en Finder", systemImage: "magnifyingglass") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Mostrar en Finder")
                            }
                        }
                    }
                }
            }
        }
        .card()
    }
}
