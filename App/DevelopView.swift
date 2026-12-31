import SwiftUI

struct DevelopView: View {
    @AppStorage("developFolder") private var folderPath = ""
    @State private var folders: [DevFolder]?
    @State private var selection: Set<URL> = []
    @State private var expanded: Set<String> = []
    @State private var showsBlocked = false
    @State private var isChoosingFolder = false
    @State private var report: CleanupReport?
    @State private var stopped: [CleanupReport.Failure] = []
    @State private var isRemoving = false
    @State private var problem: String?
    @State private var round = 0

    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private let finder = DevFolders(home: home)

    private var root: URL { folderPath.isEmpty ? Self.home.appending(path: "Developer") : URL(filePath: folderPath) }
    private var rootName: String { root.path == Self.home.path ? String(localized: "Toda mi carpeta") : FileManager.default.displayName(atPath: root.path) }
    private var available: [DevFolder] { folders?.filter { $0.blockedReason == nil } ?? [] }
    private var blocked: [DevFolder] { folders?.filter { $0.blockedReason != nil } ?? [] }
    private var renewable: [DevFolder] { available.filter { !$0.isGit } }
    private var chosen: [DevFolder] { available.filter { selection.contains($0.id) } }

    /// Marcar otra cosa cierra lo que se contaba de antes.
    private var marked: Binding<Set<URL>> { Binding { selection } set: { (selection, report, stopped) = ($0, nil, []) } }

    var body: some View {
        let available = available, chosen = chosen
        HStack(spacing: 0) {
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
            .disabled(isRemoving)
            // Con algo marcado sin medir, el tamaño anunciado no sería el que es.
            PlanColumn(plan: CleanupPlan(folders: chosen, name: describe), hint: available.isEmpty ? "" : String(localized: "Marca lo que quieras quitar"), report: report, stopped: stopped,
                       isWorking: isRemoving || chosen.contains { $0.bytes == nil }, dismiss: { report = nil }) { Task { await remove() } }
        }
        .task(id: "\(folderPath)|\(round)") { await scan() }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { if case .success(let url) = $0 { folderPath = url.path } }
    }

    private var header: some View {
        let (title, line, isBusy): (String, String?, Bool) = if let problem {
            (String(localized: "No se puede buscar ahí"), problem, false)
        } else if let folders {
            if folders.isEmpty { (String(localized: "Nada que quitar"), String(localized: "No hay dependencias, compilaciones ni historial de Git."), false) }
            else if available.isEmpty { (String(localized: "Nada que quitar"), nil, false) }
            else if renewable.isEmpty { (String(localized: "Solo hay historial de Git"), nil, false) }
            else if isMeasuring(folders) { (String(localized: "Midiendo carpetas…"), nil, true) }
            else { (String(localized: "Puedes quitar \(total(renewable).asSize)"), nil, false) }
        } else { (root.path == Self.home.path ? String(localized: "Buscando en toda tu carpeta…") : String(localized: "Buscando en \(rootName)…"), nil, true) }
        return VStack(alignment: .leading, spacing: 12) {
            PageHeader(title: title, line: line, isBusy: isBusy) {
                HeaderTools(isDisabled: isRemoving || (folders == nil && problem == nil)) { round += 1 } tabs: { CleanTabs() }
            }
            HStack(spacing: 10) {
                Text("Buscar en").foregroundStyle(Palette.muted).accessibilityHidden(true)
                FolderMenu(name: rootName) {
                    Button("Developer") { folderPath = "" }
                    Button("Toda mi carpeta") { folderPath = Self.home.path }
                    Divider()
                    Button("Elegir otra…") { isChoosingFolder = true }
                }
                .disabled(isRemoving)
            }
        }
    }

    /// Todo menos Git, que nunca se marca en bloque con lo demás.
    private var allRenewable: some View {
        let ids = Set(renewable.map(\.id)), title = String(localized: "Marcar todo")
        return HStack(spacing: 12) {
            GroupCheckbox(title: String(localized: "Marcar todo lo que se vuelve a crear"), ids: ids, selection: marked)
            Text(title).lettering(.strong).accessibilityHidden(true)
        }
        .row()
        .onTapGesture { marked.wrappedValue = ids.isSubset(of: selection) ? selection.subtracting(ids) : selection.union(ids) }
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
        GroupCheckbox(title: String(localized: "Marcar \(group)"), ids: Set(items.map(\.id)), selection: marked)
    }

    private func itemRow(_ folder: DevFolder) -> some View {
        ItemRow(name: describe(folder), detail: folder.git?.summary ?? folder.note, isCaution: folder.git?.hasUnsavedWork == true,
                bytes: folder.bytes, isMeasuring: folder.bytes == nil, url: folder.url, isOn: marked.has(folder.id))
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
        (selection, stopped) = ([], [])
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

    /// Repite el simulacro y, si algo ha cambiado, no quita nada: lo desmarca y lo cuenta.
    private func remove() async {
        let finder = finder, chosen = chosen
        guard !isRemoving, !chosen.isEmpty else { return }
        // Actualizar Brisa espera a que esto acabe.
        (isRemoving, AppModel.shared.isRemovingFolders) = (true, true)
        defer { (isRemoving, AppModel.shared.isRemovingFolders) = (false, false) }
        (report, stopped) = (nil, [])
        let problems = await Task.detached(priority: .userInitiated) {
            chosen.map { finder.remove([$0], trash: FileOperations.dryRun.trash).failures.first?.message }
        }.value
        let failed = zip(chosen, problems).compactMap { folder, problem in problem.map { (folder, $0) } }
        guard failed.isEmpty else {
            selection.subtract(failed.map(\.0.id))
            stopped = failed.map { .init(name: describe($0.0), message: $0.1) }
            return
        }
        report = await Task.detached(priority: .userInitiated) { finder.remove(chosen) }.value
        round += 1
    }
}
