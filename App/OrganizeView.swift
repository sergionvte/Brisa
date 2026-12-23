import SwiftUI

struct OrganizeView: View {
    @Environment(\.theme) private var theme
    @AppStorage("organizeMode") private var savedMode = Organizer.Mode.files
    @AppStorage(DeveloperTools.key) private var isDeveloper = false
    @AppStorage("organizeFolder") private var folderPath = ""
    @State private var plan: Organizer.Plan?
    @State private var selection: Set<URL> = []
    @State private var history: [OrganizerSession] = []
    @State private var problem: String?
    @State private var notice: String?
    @State private var isWorking = false
    @State private var isChoosingFolder = false
    @State private var preview: Preview?

    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private let organizer = Organizer(home: home, historyURL: .applicationSupportDirectory.appending(path: "Brisa/organizador.json"))

    private var mode: Organizer.Mode { isDeveloper ? savedMode : .files }
    private var folder: URL {
        folderPath.isEmpty ? (mode == .files ? .downloadsDirectory : Self.home.appending(path: "Developer")) : URL(filePath: folderPath)
    }
    private var chosen: [OrganizerMove] { plan?.moves.filter { selection.contains($0.id) } ?? [] }

    var body: some View {
        List {
            Section {
                PageHeader(title: plan.map { $0.moves.isEmpty ? "Todo en su sitio" : "\(counted($0.moves.count, "elemento", "elementos")) por ordenar" } ?? "Mirando…",
                           subtitle: "Brisa propone y tú decides. Nunca sobrescribe y se puede deshacer.", icon: .organize, color: theme.rings[2])
                    .listRowSeparator(.hidden)
                HStack {
                    if isDeveloper {
                        Picker("Qué ordenar", selection: $savedMode) {
                            Text("Archivos por tipo").tag(Organizer.Mode.files)
                            Text("Proyectos por tecnología").tag(Organizer.Mode.projects)
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        Spacer()
                    } else {
                        Text("Carpeta").foregroundStyle(.secondary)
                    }
                    Menu(folder.lastPathComponent, systemImage: "folder") {
                        Button("Descargas") { folderPath = URL.downloadsDirectory.path }
                        Button("Escritorio") { folderPath = URL.desktopDirectory.path }
                        Button("Documentos") { folderPath = URL.documentsDirectory.path }
                        if isDeveloper { Button("Developer") { folderPath = Self.home.appending(path: "Developer").path } }
                        Divider()
                        Button("Elegir otra…") { isChoosingFolder = true }
                    }
                    .fixedSize()
                }
                .padding(.vertical, 6)
                if mode == .projects {
                    Label("Mover un proyecto puede romper rutas guardadas, entornos virtuales de Python y proyectos recientes de tu editor. Por eso no hay ninguno marcado.",
                          systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                }
                if let last = history.last {
                    HStack {
                        Text("Última vez: \(last.moves.count) en \(last.folder.lastPathComponent), \(last.date.formatted(.relative(presentation: .named)))")
                        Spacer()
                        Button("Deshacer", systemImage: "arrow.uturn.backward") { undo(last) }.disabled(isWorking)
                    }
                }
            }
            if let problem {
                ContentUnavailableView("No se puede ordenar esta carpeta", systemImage: "folder.badge.questionmark", description: Text(problem))
            } else if let plan {
                if plan.moves.isEmpty {
                    ContentUnavailableView("Nada que ordenar", systemImage: "checkmark.circle", description: Text("No hay elementos sueltos que Brisa pueda clasificar."))
                }
                ForEach(Dictionary(grouping: plan.moves, by: \.group).sorted { $0.key < $1.key }, id: \.key) { group, moves in
                    Section { ForEach(moves) { row($0) } } header: { header(group, moves) }
                }
                if !plan.skipped.isEmpty {
                    Section("Se quedan donde están") {
                        ForEach(plan.skipped, id: \.self) { item in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                Text(item.reason).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                ProgressView("Preparando la propuesta…").frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom) {
            ActionBar(summary: "\(chosen.count) de \(plan?.moves.count ?? 0) elementos", isWorking: isWorking, isEnabled: !chosen.isEmpty) {
                Task { await simulate() }
            }
        }
        .toolbar { Button("Volver a mirar", systemImage: "arrow.clockwise") { Task { await reload() } }.disabled(isWorking) }
        .task(id: "\(mode.rawValue)|\(folderPath)") { await reload() }
        .onChange(of: mode) { folderPath = "" }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { folderPath = url.path }
        }
        .sheet(item: $preview) { PreviewSheet(preview: $0) }
        .alert(notice ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }) {}
    }

    private func header(_ group: String, _ moves: [OrganizerMove]) -> some View {
        let ids = Set(moves.map(\.id))
        return Toggle("\(group), \(moves.count)", isOn: Binding { ids.isSubset(of: selection) } set: {
            if $0 { selection.formUnion(ids) } else { selection.subtract(ids) }
        })
    }

    private func row(_ move: OrganizerMove) -> some View {
        Toggle(isOn: Binding { selection.contains(move.id) } set: {
            if $0 { selection.insert(move.id) } else { selection.remove(move.id) }
        }) {
            HStack {
                Text(move.from.lastPathComponent).lineLimit(1).truncationMode(.middle)
                if move.to.lastPathComponent != move.from.lastPathComponent {
                    Text("se llamará \(move.to.lastPathComponent)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }

    private func reload() async {
        plan = nil
        problem = nil
        let organizer = organizer, folder = folder, mode = mode
        let result = await Task.detached { (Result { try organizer.plan(folder, mode: mode) }, organizer.history()) }.value
        guard !Task.isCancelled else { return }
        history = result.1
        switch result.0 {
        case .success(let new):
            plan = new
            selection = mode == .files ? Set(new.moves.map(\.id)) : []
        case .failure(let error): problem = error.localizedDescription
        }
    }

    private func simulate() async {
        let organizer = organizer, moves = chosen
        let problems = await Task.detached { moves.map(organizer.problem) }.value
        let groups = Dictionary(grouping: zip(moves, problems), by: \.0.group).sorted { $0.key < $1.key }.map { group, items in
            Preview.Group(title: "\(folder.lastPathComponent)/\(group)", symbol: "folder", rows: items.map { move, problem in
                Preview.Row(name: move.from.lastPathComponent,
                            detail: move.to.lastPathComponent == move.from.lastPathComponent ? "" : "Se llamará \(move.to.lastPathComponent)", problem: problem)
            })
        }
        preview = Preview(summary: "\(moves.count) elementos se repartirían en \(groups.count) carpetas. No se borra ni se sobrescribe nada, y se puede deshacer.",
                          groups: groups, action: "Organizar") { apply(moves) }
    }

    private func apply(_ moves: [OrganizerMove]) {
        let organizer = organizer, folder = folder
        run { try organizer.apply(moves, in: folder).failures }
    }

    private func undo(_ session: OrganizerSession) {
        let organizer = organizer
        run { try organizer.undo(session) }
    }

    /// `work` devuelve los nombres que no se pudieron mover.
    private func run(_ work: @escaping @Sendable () throws -> [String]) {
        isWorking = true
        Task {
            switch await Task.detached(operation: { Result { try work() } }).value {
            case .success(let failures) where !failures.isEmpty: notice = "No se pudo mover: \(failures.joined(separator: ", "))"
            case .success: break
            case .failure(let error): notice = error.localizedDescription
            }
            await reload()
            isWorking = false
        }
    }
}
