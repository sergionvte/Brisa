import SwiftUI

struct OrganizeView: View {
    @AppStorage("organizeMode") private var savedMode = Organizer.Mode.files
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @AppStorage("organizeFolder") private var folderPath = ""
    @State private var plan: Organizer.Plan?
    @State private var selection: Set<URL> = []
    @State private var expanded: Set<String> = []
    @State private var showsSkipped = false
    @State private var undoing: OrganizerSession?
    @State private var problem: String?
    @State private var notice: String?
    @State private var isChoosingFolder = false
    @State private var preview: Preview?

    private let store = OrganizerStore.shared
    private var isWorking: Bool { store.isWorking }

    private var mode: Organizer.Mode { isDeveloper ? savedMode : .files }
    private var folder: URL {
        folderPath.isEmpty ? (mode == .files ? .downloadsDirectory : KnownFolder.developer.url) : URL(filePath: folderPath)
    }
    private var chosen: [OrganizerMove] { plan?.moves.filter { selection.contains($0.id) } ?? [] }

    var body: some View {
        let hasMoves = plan?.moves.isEmpty == false, count = chosen.count
        Page {
            header
        } content: {
            if mode == .projects && hasMoves {
                Notice(String(localized: "Mover un proyecto puede romper rutas guardadas, entornos virtuales de Python y proyectos recientes de tu editor."))
            }
            if let plan, !plan.moves.isEmpty || !plan.skipped.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(Dictionary(grouping: plan.moves, by: \.group).sorted { $0.key < $1.key }, id: \.key) { group, moves in groupRows(group, moves) }
                    if !plan.skipped.isEmpty { skippedRows(plan.skipped) }
                }
                .rowsCard()
            }
        }
        .safeAreaInset(edge: .bottom) {
            if hasMoves {
                ActionBar(summary: count == 0 ? String(localized: "Marca lo que quieras ordenar") : counted(count, String(localized: "marcado"), String(localized: "marcados")), isWorking: isWorking, isEnabled: count > 0) {
                    Task { await simulate() }
                }
            }
        }
        .toolbar {
            if isDeveloper {
                ToolbarItem(placement: .principal) {
                    // Cada modo empieza en su carpeta. Aquí y no al cambiar `mode`: si no, borraría la que se elige desde fuera a la vez que el modo.
                    Picker("Qué ordenar", selection: Binding { savedMode } set: { if $0 != savedMode { (savedMode, folderPath) = ($0, "") } }) {
                        Text("Archivos").tag(Organizer.Mode.files)
                        Text("Proyectos").tag(Organizer.Mode.projects)
                    }.pickerStyle(.segmented).disabled(isWorking)
                }
            }
        }
        .refreshButton(isDisabled: isWorking || (plan == nil && problem == nil)) { Task { await reload() } }
        .task(id: "\(mode.rawValue)|\(folderPath)|\(store.revision)") { await reload() }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { folderPath = url.path }
        }
        .sheet(item: $preview) { PreviewSheet(preview: $0).themed() }
        .alert("¿Deshacer lo último?", isPresented: Binding { undoing != nil } set: { if !$0 { undoing = nil } }, presenting: undoing) { session in
            Button("Cancelar", role: .cancel) {}
            Button("Deshacer") { run { try await store.undo(session)?.failures } }
        } message: { session in
            Text("\(counted(session.moves.count, String(localized: "elemento volverá"), String(localized: "elementos volverán"))) a \(KnownFolder.name(of: session.folder)).")
        }
        .alert(notice ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }) {}
    }

    private var header: some View {
        let (title, line): (String, String?) = if let problem { (String(localized: "No se puede ordenar esta carpeta"), problem) } else if let plan {
            if plan.moves.isEmpty { (String(localized: "Todo en su sitio"), String(localized: "No hay nada suelto que ordenar.")) }
            else if mode == .files { (String(localized: "\(counted(plan.moves.count, String(localized: "archivo"), String(localized: "archivos"))) por ordenar"), nil) }
            else { (String(localized: "\(counted(plan.moves.count, String(localized: "proyecto"), String(localized: "proyectos"))) por ordenar"), nil) }
        } else { (String(localized: "Preparando la propuesta…"), nil) }
        return PageHeader(title: title, line: line, isBusy: plan == nil && problem == nil) {
            HStack(spacing: 8) {
                if let last = store.history.last { Button("Deshacer lo último") { undoing = last }.buttonStyle(.pill) }
                FolderMenu(name: KnownFolder.name(of: folder)) {
                    ForEach(KnownFolder.quick + (isDeveloper ? [.developer] : [])) { place in
                        Button(place.name) { folderPath = place.url.path }
                    }
                    Divider()
                    Button("Elegir otra…") { isChoosingFolder = true }
                }
            }
            .disabled(isWorking)
        }
    }

    @ViewBuilder private func groupRows(_ group: String, _ moves: [OrganizerMove]) -> some View {
        DisclosureRow(title: group, value: "\(moves.count)", isExpanded: $expanded.has(group)) {
            GroupCheckbox(title: String(localized: "Marcar \(group)"), ids: Set(moves.map(\.id)), selection: $selection)
        }
        if expanded.contains(group) {
            ForEach(moves) { ItemRow(name: $0.from.lastPathComponent, detail: rename($0), url: $0.from, isOn: $selection.has($0.id)) }
        }
    }

    @ViewBuilder private func skippedRows(_ skipped: [Organizer.Skipped]) -> some View {
        DisclosureRow(title: counted(skipped.count, String(localized: "se queda donde está"), String(localized: "se quedan donde están")), isMuted: true, isExpanded: $showsSkipped)
        if showsSkipped { ForEach(skipped, id: \.self) { ItemRow(name: $0.name, detail: $0.reason) } }
    }

    private func rename(_ move: OrganizerMove) -> String? { move.isRenamed ? String(localized: "Se llamará \(move.to.lastPathComponent)") : nil }

    private func reload() async {
        plan = nil
        problem = nil
        await store.loadHistory()
        let result = await store.plan(folder, mode: mode)
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let new):
            plan = new
            selection = mode == .files ? Set(new.moves.map(\.id)) : []
        case .failure(let error): problem = error.localizedDescription
        }
    }

    private func simulate() async {
        let folder = folder, planned = await store.simulate(chosen), approved = planned.filter { $0.problem == nil }.map(\.move)
        let groups = Dictionary(grouping: planned, by: \.move.group).sorted { $0.key < $1.key }.map { group, items in
            Preview.Group(title: "\(KnownFolder.name(of: folder))/\(group)", symbol: "folder", rows: items.map {
                Preview.Row(name: $0.move.from.lastPathComponent, detail: rename($0.move) ?? "", problem: $0.problem)
            })
        }
        preview = Preview(text: .organize(approved.map(\.group), mode: mode), groups: groups) { run { try await store.apply(approved, in: folder)?.failures } }
    }

    /// `work` devuelve los nombres que no se pudieron mover, o nulo si el panel de la barra ya estaba ordenando.
    private func run(_ work: @escaping () async throws -> [String]?) {
        Task {
            do {
                guard let failures = try await work() else { return notice = String(localized: "Brisa ya está ordenando.") }
                if !failures.isEmpty { notice = String(localized: "No se pudo mover: \(failures.joined(separator: ", "))") }
            } catch { notice = error.localizedDescription }
        }
    }
}
