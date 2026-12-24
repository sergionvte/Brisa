import SwiftUI

struct AppsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var chosen: InstalledApp?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(eyebrow: "Apps", title: model.installed.isEmpty ? "Buscando apps…" : "\(model.installed.count) apps instaladas",
                       subtitle: "Al desinstalar una, Brisa busca también lo que deja por el disco.")
            List(model.installed.filter { search.isEmpty || $0.name.localizedStandardContains(search) }) { app in
                HStack(spacing: 12) {
                    Image(nsImage: Icons.icon(for: app.url.path)).resizable().frame(width: 36, height: 36).accessibilityHidden(true)
                    Text(app.name).font(.body.weight(.medium))
                    Spacer()
                    if app.bytes > 0 { Text(app.bytes.asSize).foregroundStyle(.secondary).monospacedDigit() }
                    if app.bundleID != Bundle.main.bundleIdentifier {
                        Button("Desinstalar…") { chosen = app }.buttonStyle(.pill).accessibilityLabel("Desinstalar \(app.name)")
                    }
                }
                .padding(.vertical, 5).listRowSeparatorTint(Palette.line)
            }
            .listPanel()
        }
        .listPage(bottom: 24)
        .searchable(text: $search, prompt: "Buscar app")
        .overlay { if model.installed.isEmpty { ProgressView() } }
        .task { await model.loadInstalled() }
        .sheet(item: $chosen) { app in UninstallSheet(app: app) { message = $0 } }
        .alert(message ?? "", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) {}
    }
}

private struct UninstallSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let app: InstalledApp
    let onFinish: (String) -> Void
    @State private var leftovers: [Leftover]?
    @State private var selection: Set<URL> = []
    @State private var isWorking = false

    private var problem: String? {
        if model.isOpen(app) { return "\(app.name) está abierta. Ciérrala antes de desinstalarla." }
        return (try? FileOperations.dryRun.trash(app.url)) == nil ? "Brisa no tiene permiso para moverla. Arrástrala a la papelera desde Finder." : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(nsImage: Icons.icon(for: app.url.path)).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Desinstalar \(app.name)").headline(22)
                    Text("Vista previa: todavía no se ha tocado nada. La app y lo que marques irán a la papelera. Lo que puede contener documentos o ajustes tuyos aparece sin marcar.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill") }
            List {
                HStack {
                    Label(app.url.lastPathComponent, systemImage: "app")
                    Spacer()
                    Text(app.bytes.asSize).foregroundStyle(.secondary).monospacedDigit()
                }
                if let leftovers {
                    if leftovers.isEmpty { Text("No se han encontrado restos que se puedan quitar.").foregroundStyle(.secondary) }
                    ForEach(leftovers) { item in
                        Toggle(isOn: Binding { selection.contains(item.id) } set: {
                            if $0 { selection.insert(item.id) } else { selection.remove(item.id) }
                        }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                    Text(item.url.deletingLastPathComponent().lastPathComponent + (item.mayHoldData ? ", puede tener datos tuyos" : ""))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(item.bytes.asSize).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                } else { ProgressView("Buscando restos…") }
            }
            HStack {
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }.buttonStyle(.pill).keyboardShortcut(.cancelAction)
                Button("Mover a la papelera", role: .destructive) {
                    isWorking = true
                    Task {
                        let result = await model.uninstall(app, leftovers: (leftovers ?? []).filter { selection.contains($0.id) })
                        dismiss()
                        onFinish(result)
                    }
                }
                .buttonStyle(.primaryPill).disabled(leftovers == nil || isWorking || problem != nil)
            }
            .controlSize(.large)
        }
        .padding(24).frame(width: 560, height: 480)
        .task {
            let found = await model.leftovers(of: app)
            selection = Set(found.filter { !$0.mayHoldData }.map(\.id))
            leftovers = found
        }
    }
}
