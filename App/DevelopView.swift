import SwiftUI

struct DevelopView: View {
    @AppStorage("developFolder") private var folderPath = ""
    @State private var folders: [DevFolder]?
    @State private var selection: Set<URL> = []
    @State private var isChoosingFolder = false
    @State private var preview: Preview?
    @State private var isRemoving = false
    @State private var problem: String?
    @State private var notice: String?
    @State private var round = 0

    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private let finder = DevFolders(home: home)

    private var root: URL { folderPath.isEmpty ? Self.home.appending(path: "Developer") : URL(filePath: folderPath) }
    private var chosen: [DevFolder] { folders?.filter { selection.contains($0.id) } ?? [] }
    private var renewable: Set<URL> { Set(folders?.filter { !$0.isGit }.map(\.id) ?? []) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(eyebrow: "Desarrollo", title: headline, subtitle: "Dependencias y compilaciones que tus herramientas vuelven a crear.")
            HStack {
                Menu(root.lastPathComponent, systemImage: "folder") {
                    Button("Developer") { folderPath = "" }
                    Button("Toda mi carpeta") { folderPath = Self.home.path }
                    Divider()
                    Button("Elegir otra…") { isChoosingFolder = true }
                }
                .fixedSize().tint(Palette.ink)
                Spacer()
                Button(renewable.isSubset(of: selection) && !renewable.isEmpty ? "Desmarcar" : "Marcar todo lo recreable") {
                    if renewable.isSubset(of: selection) { selection.subtract(renewable) } else { selection.formUnion(renewable) }
                }
                .buttonStyle(.pill).disabled(renewable.isEmpty)
            }
            list.listPanel()
        }
        .listPage(bottom: 12)
        .safeAreaInset(edge: .bottom) {
            ActionBar(summary: "\(counted(chosen.count, "carpeta", "carpetas")), \(chosen.reduce(0) { $0 + ($1.bytes ?? 0) }.asSize)", isWorking: isRemoving,
                      isEnabled: !chosen.isEmpty) { Task { await simulate() } }
        }
        .toolbar { Button("Buscar de nuevo", systemImage: "arrow.clockwise") { round += 1 }.disabled(isRemoving) }
        .task(id: "\(folderPath)|\(round)") { await scan() }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { if case .success(let url) = $0 { folderPath = url.path } }
        .sheet(item: $preview) { PreviewSheet(preview: $0) }
        .alert(notice ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }) {}
    }

    private var headline: String {
        guard let folders else { return "Buscando…" }
        let found = folders.filter { !$0.isGit }
        return found.isEmpty ? "Nada que recuperar" : "\(found.reduce(0) { $0 + ($1.bytes ?? 0) }.asSize) recreables"
    }

    private var list: some View {
        List {
            if let problem {
                ContentUnavailableView("No se puede buscar ahí", systemImage: "folder.badge.questionmark", description: Text(problem))
            } else if let folders {
                if folders.isEmpty {
                    ContentUnavailableView("Nada que quitar", systemImage: "checkmark.circle", description: Text("No hay carpetas de dependencias, compilaciones ni Git."))
                }
                ForEach(groups(folders), id: \.0) { group, items in
                    Section { ForEach(items) { row($0) } } header: { header(group, items) } footer: {
                        if group == DevFolders.gitGroup {
                            Text("Quitar un .git borra el historial de ese proyecto. Los archivos se quedan.").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                ProgressView("Buscando en \(root.lastPathComponent)…").frame(maxWidth: .infinity)
            }
        }
    }

    private func groups(_ folders: [DevFolder]) -> [(String, [DevFolder])] {
        Dictionary(grouping: folders, by: \.group)
            .map { ($0.key, $0.value.sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }) }
            .sorted { ($0.0 == DevFolders.gitGroup ? 1 : 0, $0.0) < ($1.0 == DevFolders.gitGroup ? 1 : 0, $1.0) }
    }

    /// Ruta corta: "portfolio/frontend/node_modules".
    private func describe(_ folder: DevFolder) -> String {
        let base = folder.isShared ? Self.home.path : root.path
        let path = folder.url.path
        return path.hasPrefix(base + "/") ? (folder.isShared ? "~/" : "") + path.dropFirst(base.count + 1) : path
    }

    private func header(_ group: String, _ items: [DevFolder]) -> some View {
        let ids = Set(items.filter { $0.blockedReason == nil }.map(\.id))
        return HStack {
            Toggle(group, isOn: Binding { !ids.isEmpty && ids.isSubset(of: selection) } set: {
                if $0 { selection.formUnion(ids) } else { selection.subtract(ids) }
            }).disabled(ids.isEmpty)
            Spacer()
            Text(items.reduce(0) { $0 + ($1.bytes ?? 0) }.asSize).monospacedDigit()
        }
    }

    private func row(_ folder: DevFolder) -> some View {
        HStack {
            Toggle(isOn: Binding { selection.contains(folder.id) } set: {
                if $0 { selection.insert(folder.id) } else { selection.remove(folder.id) }
            }) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(describe(folder)).lineLimit(1).truncationMode(.middle)
                    HStack(spacing: 4) {
                        if folder.git?.hasUnsavedWork == true { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityLabel("Atención") }
                        Text(folder.blockedReason ?? folder.git?.summary ?? folder.note)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(folder.blockedReason != nil)
            Spacer()
            if let bytes = folder.bytes { Text(bytes.asSize).foregroundStyle(.secondary).monospacedDigit() } else { ProgressView().controlSize(.mini) }
            Button("Mostrar en Finder", systemImage: "magnifyingglass") { NSWorkspace.shared.activateFileViewerSelecting([folder.url]) }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help("Mostrar en Finder")
        }
    }

    private func scan() async {
        folders = nil
        problem = nil
        selection = []
        let finder = finder, root = root
        // Sin .detached a secas: al cambiar de carpeta se cancela también la búsqueda.
        let search = Task.detached(priority: .userInitiated) { try finder.scan(root) }
        let result = await withTaskCancellationHandler { await search.result } onCancel: { search.cancel() }
        guard !Task.isCancelled else { return }
        switch result {
        case .failure(let error): problem = error.localizedDescription
        case .success(let found):
            folders = found
            for folder in found {
                let bytes = await Task.detached(priority: .utility) { CleanupScanner.size(of: folder.url) }.value
                guard !Task.isCancelled else { return }
                if let index = folders?.firstIndex(where: { $0.id == folder.id }) { folders?[index].bytes = bytes }
            }
        }
    }

    private func simulate() async {
        let finder = finder, chosen = chosen
        let problems = await Task.detached(priority: .userInitiated) {
            chosen.map { finder.remove([$0], trash: FileOperations.dryRun.trash).failures.first?.message }
        }.value
        func rows(git: Bool) -> [Preview.Row] {
            zip(chosen, problems).filter { $0.0.isGit == git }.map { folder, problem in
                Preview.Row(name: describe(folder), detail: folder.git?.summary ?? folder.note, bytes: folder.bytes, problem: problem)
            }
        }
        let git = rows(git: true), rest = rows(git: false)
        let total = (git + rest).filter { $0.problem == nil }.reduce(0) { $0 + ($1.bytes ?? 0) }
        preview = Preview(summary: "\(total.asSize) irían a la papelera. Hasta que la vacíes, puedes devolverlo a su sitio.", groups: [
            .init(title: "Pierden su historial de Git", symbol: "exclamationmark.triangle.fill", isRisky: true, rows: git),
            .init(title: "Se pueden volver a crear", symbol: "arrow.clockwise", rows: rest),
        ], warning: gitWarning(chosen), action: "Mover a la papelera") { remove(chosen) }
    }

    /// Nombra lo que se perdería de verdad: trabajo que no está en ningún otro sitio.
    private func gitWarning(_ chosen: [DevFolder]) -> String? {
        let git = chosen.filter(\.isGit)
        guard !git.isEmpty else { return nil }
        let unsaved = git.filter { $0.git?.hasUnsavedWork == true }.map { $0.url.deletingLastPathComponent().lastPathComponent }
        return unsaved.isEmpty ? "Entiendo que dejo \(counted(git.count, "proyecto", "proyectos")) sin historial en este Mac"
            : "Entiendo que perderé trabajo que no está subido a ningún sitio en: \(unsaved.formatted(.list(type: .and)))"
    }

    private func remove(_ chosen: [DevFolder]) {
        let finder = finder
        isRemoving = true
        Task {
            let report = await Task.detached(priority: .userInitiated) { finder.remove(chosen) }.value
            isRemoving = false
            var lines = ["\(counted(chosen.count - report.failures.count, "carpeta", "carpetas")) en la papelera (\(report.trashedBytes.asSize)). Vacíala para recuperar el espacio."]
            if !report.failures.isEmpty { lines.append("Sin quitar: " + report.failures.map { "\($0.name): \($0.message)" }.joined(separator: "; ")) }
            notice = lines.joined(separator: "\n")
            round += 1
        }
    }
}

extension GitState {
    var summary: String {
        var parts: [String] = []
        if changes > 0 { parts.append(changes == 1 ? "1 archivo con cambios" : "\(changes) archivos con cambios") }
        if !hasRemote { parts.append("sin copia en un servidor") } else if unpushed > 0 { parts.append(unpushed == 1 ? "1 commit sin subir" : "\(unpushed) commits sin subir") }
        return parts.isEmpty ? "Todo subido" : parts.joined(separator: ", ").capitalizedFirst
    }
}
private extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
