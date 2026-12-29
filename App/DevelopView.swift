import SwiftUI

struct DevelopView: View {
    @AppStorage("developFolder") private var folderPath = ""
    @State private var folders: [DevFolder]?
    @State private var selection: Set<URL> = []
    @State private var expanded: Set<String> = []
    @State private var showsBlocked = false
    @State private var isChoosingFolder = false
    @State private var preview: Preview?
    @State private var isRemoving = false
    @State private var problem: String?
    @State private var notice: String?
    @State private var round = 0

    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private let finder = DevFolders(home: home)

    private var root: URL { folderPath.isEmpty ? Self.home.appending(path: "Developer") : URL(filePath: folderPath) }
    private var rootName: String { root.path == Self.home.path ? String(localized: "Toda mi carpeta") : FileManager.default.displayName(atPath: root.path) }
    private var available: [DevFolder] { folders?.filter { $0.blockedReason == nil } ?? [] }
    private var blocked: [DevFolder] { folders?.filter { $0.blockedReason != nil } ?? [] }
    private var renewable: [DevFolder] { available.filter { !$0.isGit } }
    private var chosen: [DevFolder] { available.filter { selection.contains($0.id) } }

    var body: some View {
        let available = available, chosen = chosen
        Page {
            header
        } content: {
            let renewable = renewable, git = available.filter(\.isGit)
            if !renewable.isEmpty {
                Block(String(localized: "Todo lo que se vuelve a crear"), value: size(renewable), isOverRows: true) {
                    LazyVStack(spacing: 0) {
                        allRenewable
                        ForEach(groups(renewable), id: \.0) { group, items in
                            DisclosureRow(title: group, value: total(items).asSize, isMeasuring: isMeasuring(items), isExpanded: $expanded.has(group)) { checkbox(group, items) }
                            if expanded.contains(group) { ForEach(items, content: itemRow) }
                        }
                    }
                    .rowsCard()
                }
            }
            if !git.isEmpty { gitBlock(git) }
            if !blocked.isEmpty {
                LazyVStack(spacing: 0) {
                    DisclosureRow(title: counted(blocked.count, String(localized: "no se puede quitar"), String(localized: "no se pueden quitar")), isMuted: true, isExpanded: $showsBlocked)
                    if showsBlocked {
                        ForEach(blocked) { ItemRow(name: describe($0), detail: $0.blockedReason, bytes: $0.bytes, isMeasuring: $0.bytes == nil, url: $0.url) }
                    }
                }
                .rowsCard()
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !available.isEmpty {
                // Con algo marcado sin medir, la vista previa anunciaría un tamaño que no es.
                ActionBar(summary: chosen.isEmpty ? String(localized: "Marca lo que quieras quitar") : String(localized: "\(total(chosen).asSize) marcados"),
                          isWorking: isRemoving || chosen.contains { $0.bytes == nil }, isEnabled: !chosen.isEmpty) { Task { await simulate() } }
            }
        }
        .refreshButton(isDisabled: isRemoving || (folders == nil && problem == nil)) { round += 1 }
        .task(id: "\(folderPath)|\(round)") { await scan() }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { if case .success(let url) = $0 { folderPath = url.path } }
        .sheet(item: $preview) { PreviewSheet(preview: $0).themed() }
        .alert(notice ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }) {}
    }

    private var header: some View {
        let (title, line, isBusy): (String, String?, Bool) = if let problem {
            (String(localized: "No se puede buscar ahí"), problem, false)
        } else if let folders {
            if folders.isEmpty { (String(localized: "Nada que quitar"), String(localized: "No hay dependencias, compilaciones ni historial de Git."), false) }
            else if available.isEmpty { (String(localized: "Nada que quitar"), nil, false) }
            else if renewable.isEmpty { (String(localized: "Solo hay historial de Git"), nil, false) }
            else if isMeasuring(folders) { (String(localized: "Midiendo carpetas…"), nil, true) }
            else { (String(localized: "\(total(renewable).asSize) que se vuelven a crear"), nil, false) }
        } else { (root.path == Self.home.path ? String(localized: "Buscando en toda tu carpeta…") : String(localized: "Buscando en \(rootName)…"), nil, true) }
        return PageHeader(title: title, line: line, isBusy: isBusy) {
            FolderMenu(name: rootName) {
                Button("Developer") { folderPath = "" }
                Button("Toda mi carpeta") { folderPath = Self.home.path }
                Divider()
                Button("Elegir otra…") { isChoosingFolder = true }
            }
            .disabled(isRemoving)
        }
    }

    /// Todo menos Git, que nunca se marca en bloque con lo demás.
    private var allRenewable: some View {
        let ids = Set(renewable.map(\.id)), title = String(localized: "Marcar todo")
        return HStack(spacing: 12) {
            GroupCheckbox(title: String(localized: "Marcar todo lo que se vuelve a crear"), ids: ids, selection: $selection)
            Text(title).lettering(.strong).accessibilityHidden(true)
        }
        .row()
        .onTapGesture { if ids.isSubset(of: selection) { selection.subtract(ids) } else { selection.formUnion(ids) } }
    }

    /// Aparte y al final. Lo que se pierde se lee sin desplegar nada.
    private func gitBlock(_ items: [DevFolder]) -> some View {
        let group = DevFolders.gitGroup
        return Block(group, value: size(items), isCaution: true, isOverRows: true) {
            LazyVStack(spacing: 0) {
                DisclosureRow(title: counted(items.count, String(localized: "proyecto"), String(localized: "proyectos")), value: total(items).asSize, isMeasuring: isMeasuring(items),
                              note: RowNote(String(localized: "Si quitas un .git, pierdes el historial de ese proyecto. Los archivos se quedan."), .danger), isExpanded: $expanded.has(group)) {
                    checkbox(group, items)
                }
                if expanded.contains(group) { ForEach(bySize(items), content: itemRow) }
            }
            .rowsCard()
        }
    }

    private func checkbox(_ group: String, _ items: [DevFolder]) -> some View {
        GroupCheckbox(title: String(localized: "Marcar \(group)"), ids: Set(items.map(\.id)), selection: $selection)
    }

    private func itemRow(_ folder: DevFolder) -> some View {
        ItemRow(name: describe(folder), detail: folder.git?.summary ?? folder.note, isCaution: folder.git?.hasUnsavedWork == true,
                bytes: folder.bytes, isMeasuring: folder.bytes == nil, url: folder.url, isOn: $selection.has(folder.id))
    }

    private func isMeasuring(_ folders: [DevFolder]) -> Bool { folders.contains { $0.bytes == nil } }
    /// Nulo mientras se mide: a medias, la cifra engaña.
    private func size(_ folders: [DevFolder]) -> String? { isMeasuring(folders) ? nil : total(folders).asSize }
    private func bySize(_ folders: [DevFolder]) -> [DevFolder] { folders.sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) } }
    private func total(_ folders: [DevFolder]) -> Int64 { folders.reduce(0) { $0 + ($1.bytes ?? 0) } }

    private func groups(_ folders: [DevFolder]) -> [(String, [DevFolder])] {
        Dictionary(grouping: folders, by: \.group).map { ($0.key, bySize($0.value)) }.sorted { $0.0 < $1.0 }
    }

    /// Ruta corta: "portfolio/frontend/node_modules".
    private func describe(_ folder: DevFolder) -> String {
        let base = folder.isShared ? Self.home.path : root.path
        let path = folder.url.path
        return path.hasPrefix(base + "/") ? (folder.isShared ? "~/" : "") + path.dropFirst(base.count + 1) : path
    }

    private func scan() async {
        folders = nil
        problem = nil
        selection = []
        let finder = finder, root = root
        let result = await inBackground(.userInitiated) { Result { try finder.scan(root) } }
        guard !Task.isCancelled else { return }
        switch result {
        case .failure(let error): problem = error.localizedDescription
        case .success(let found):
            folders = found
            for folder in found {
                let bytes = await inBackground { CleanupScanner.size(of: folder.url) }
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
        let planned = Array(zip(chosen, problems)), approved = planned.filter { $0.1 == nil }.map(\.0)
        func rows(git: Bool) -> [Preview.Row] {
            planned.filter { $0.0.isGit == git }.map { folder, problem in
                Preview.Row(name: describe(folder), detail: folder.git?.summary ?? folder.note, bytes: folder.bytes, problem: problem)
            }
        }
        preview = Preview(text: .cleanup(planned.map { .init(bytes: $0.0.bytes ?? 0, isSkipped: $0.1 != nil) }), groups: [
            .init(title: String(localized: "Pierden su historial de Git"), mark: .loss, rows: rows(git: true)),
            .init(title: String(localized: "Se pueden volver a crear"), mark: .renewable, rows: rows(git: false)),
        ], warning: gitWarning(approved).map { .init(text: $0, isDanger: true) }) { remove(approved) }
    }

    /// Nombra lo que se perdería de verdad: trabajo que no está en ningún otro sitio.
    private func gitWarning(_ chosen: [DevFolder]) -> String? {
        let git = chosen.filter(\.isGit)
        guard !git.isEmpty else { return nil }
        let unsaved = git.filter { $0.git?.hasUnsavedWork == true }.map { $0.url.deletingLastPathComponent().lastPathComponent }
        return unsaved.isEmpty ? String(localized: "Entiendo que dejo \(counted(git.count, String(localized: "proyecto"), String(localized: "proyectos"))) sin historial en este Mac")
            : String(localized: "Entiendo que perderé trabajo que no está subido a ningún sitio en: \(unsaved.formatted(.list(type: .and)))")
    }

    private func remove(_ chosen: [DevFolder]) {
        let finder = finder
        isRemoving = true
        Task {
            let report = await Task.detached(priority: .userInitiated) { finder.remove(chosen) }.value
            isRemoving = false
            var lines = [String(localized: "\(counted(chosen.count - report.failures.count, String(localized: "carpeta"), String(localized: "carpetas"))) en la papelera (\(report.trashedBytes.asSize)). Vacíala para recuperar el espacio.")]
            if !report.failures.isEmpty { lines.append(String(localized: "Sin quitar:") + " " + report.failures.map { "\($0.name): \($0.message)" }.joined(separator: "; ")) }
            notice = lines.joined(separator: "\n")
            round += 1
        }
    }
}

extension GitState {
    var summary: String {
        var parts: [String] = []
        if changes > 0 { parts.append(changes == 1 ? String(localized: "1 archivo con cambios") : String(localized: "\(changes) archivos con cambios")) }
        if !hasRemote { parts.append(String(localized: "sin copia en un servidor")) } else if unpushed > 0 { parts.append(unpushed == 1 ? String(localized: "1 commit sin subir") : String(localized: "\(unpushed) commits sin subir")) }
        return parts.isEmpty ? String(localized: "Todo subido") : parts.joined(separator: ", ").capitalizedFirst
    }
}
private extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
