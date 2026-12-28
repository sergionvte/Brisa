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
    @State private var needsPermission = false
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
        Page(spacing: 20) {
            header
        } content: {
            folders
            if mode == .projects && hasMoves {
                Notice(String(localized: "Mover un proyecto puede romper rutas guardadas, entornos virtuales de Python y proyectos recientes de tu editor."))
            }
            if let plan { proposal(plan) }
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

    private var name: String { KnownFolder.name(of: folder) }

    private var header: some View {
        let (title, line): (String, String?) = if needsPermission {
            (String(localized: "Brisa no puede ver \(name)"), String(localized: "Actívalo en Ajustes, en Archivos y carpetas."))
        } else if let problem { (String(localized: "No se puede ordenar esta carpeta"), problem) } else if let plan {
            if plan.moves.isEmpty { (String(localized: "Todo en su sitio"), String(localized: "No hay nada suelto que ordenar.")) }
            else {
                (String(localized: "\(mode == .files ? counted(plan.moves.count, String(localized: "archivo"), String(localized: "archivos")) : counted(plan.moves.count, String(localized: "proyecto"), String(localized: "proyectos"))) por ordenar"),
                 String(localized: "Dentro de \(name). No se sobrescribe nada."))
            }
        } else { (String(localized: "Mirando \(name)…"), nil) }
        return VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: title, line: line, isBusy: plan == nil && problem == nil) {
                if let last = store.history.last { Button("Deshacer lo último") { undoing = last }.buttonStyle(.pill).disabled(isWorking) }
            }
            if needsPermission {
                HStack(spacing: 8) {
                    Button("Abrir Ajustes") { openPrivacySettings("Privacy_FilesAndFolders") }.buttonStyle(.primaryPill)
                    Button("Reintentar") { Task { await reload() } }.buttonStyle(.pill)
                }
                .controlSize(.large)
            }
        }
    }

    /// Siempre a la vista: también es la salida cuando no hay nada que ordenar o la carpeta no se puede leer.
    private var folders: some View {
        let places = KnownFolder.quick + (isDeveloper ? [.developer] : []), isKnown = places.contains { $0.url.isSamePlace(as: folder) }
        return HStack(spacing: 12) {
            ForEach(places) { place in
                FolderButton(folder: place, size: .page, isChosen: place.url.isSamePlace(as: folder)) { folderPath = place.url.path }
            }
            if isKnown {
                Button { isChoosingFolder = true } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).frame(height: 24)
                        Spacer(minLength: 0)
                        Text("Otra…")
                    }
                }
                .buttonStyle(FolderButtonStyle(size: .page, isOutline: true)).help("Elegir otra carpeta").accessibilityLabel("Elegir otra carpeta")
            } else {
                FolderButton(folder: KnownFolder(name: name, url: folder), size: .page, isChosen: true, note: String(localized: "Cambiar…")) { isChoosingFolder = true }
            }
        }
        .disabled(isWorking)
    }

    @ViewBuilder private func proposal(_ plan: Organizer.Plan) -> some View {
        let groups = plan.moves.byGroup.sorted { $0.name < $1.name }, renamed = plan.moves.count(where: \.isRenamed)
        if !groups.isEmpty {
            Block(String(localized: "Propuesta: \(counted(groups.count, String(localized: "carpeta"), String(localized: "carpetas")))"),
                  value: renamed == 0 ? nil : counted(renamed, String(localized: "cambiará de nombre"), String(localized: "cambiarán de nombre"))) {
                LazyVStack(spacing: 0) {
                    ForEach(groups) { groupRows($0.name, $0.moves) }
                    if !plan.skipped.isEmpty { skippedRows(plan.skipped) }
                }
                .rowsCard()
            }
        } else if !plan.skipped.isEmpty { LazyVStack(spacing: 0) { skippedRows(plan.skipped) }.rowsCard() }
    }

    @ViewBuilder private func groupRows(_ group: String, _ moves: [OrganizerMove]) -> some View {
        DisclosureRow(title: group, value: "\(moves.count)", isExpanded: $expanded.has(group)) {
            GroupCheckbox(title: String(localized: "Marcar \(group)"), ids: Set(moves.map(\.id)), selection: $selection)
        } lead: {
            FolderGlyph()
        }
        if expanded.contains(group) {
            ForEach(moves) { ItemRow(name: $0.from.lastPathComponent, detail: $0.newName, url: $0.from, isOn: $selection.has($0.id)) }
        }
    }

    @ViewBuilder private func skippedRows(_ skipped: [Organizer.Skipped]) -> some View {
        DisclosureRow(title: counted(skipped.count, String(localized: "se queda donde está"), String(localized: "se quedan donde están")), isMuted: true, isExpanded: $showsSkipped)
        if showsSkipped { ForEach(skipped, id: \.self) { ItemRow(name: $0.name, detail: $0.reason) } }
    }

    private func reload() async {
        plan = nil
        (problem, needsPermission) = (nil, false)
        await store.loadHistory()
        let result = await store.plan(folder, mode: mode)
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let new):
            plan = new
            selection = mode == .files ? Set(new.moves.map(\.id)) : []
            // Lo que cambia de nombre se ve sin tener que buscarlo.
            expanded = Set(new.moves.byGroup.filter(\.hasRenames).map(\.name))
        case .failure(let error): (problem, needsPermission) = (error.localizedDescription, error.isPermissionDenied)
        }
    }

    private func simulate() async {
        let folder = folder, name = name, planned = await store.simulate(chosen), approved = planned.approved
        let groups = Dictionary(grouping: planned, by: \.move.group).sorted { $0.key < $1.key }.map { group, items in
            Preview.Group(title: "\(name)/\(group)", symbol: "folder", rows: items.map {
                Preview.Row(name: $0.move.from.lastPathComponent, detail: $0.move.newName ?? "", problem: $0.problem)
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
