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
    /// Cómo acabó lo último; se enseña hasta cerrarlo o marcar otra cosa.
    @State private var outcome: Outcome?
    /// Lo que ha parado el simulacro: no se ha movido nada y ya no está marcado.
    @State private var stopped: [CleanupReport.Failure] = []
    @State private var isChecking = false
    @State private var isWide = false

    private enum Outcome {
        case organized(Organizer.Applied, Organizer.Mode)
        case undone(Organizer.Restored)
    }

    private let store = OrganizerStore.shared
    private var isWorking: Bool { store.isWorking || isChecking }

    private var mode: Organizer.Mode { isDeveloper ? savedMode : .files }
    private var folder: URL {
        folderPath.isEmpty ? (mode == .files ? .downloadsDirectory : KnownFolder.developer.url) : URL(filePath: folderPath)
    }
    private var chosen: [OrganizerMove] { plan?.moves.filter { selection.contains($0.id) } ?? [] }

    /// Marcar otra cosa cierra lo que se contaba de antes.
    private var marked: Binding<Set<URL>> { Binding { selection } set: { (selection, outcome, stopped) = ($0, nil, []) } }

    var body: some View {
        HStack(spacing: 0) {
            page
            column
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 800 } action: { isWide = $0 }
        .task(id: "\(mode.rawValue)|\(folderPath)|\(store.revision)") { await reload() }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { choose(url) }
        }
        .alert("¿Deshacer lo último?", isPresented: Binding { undoing != nil } set: { if !$0 { undoing = nil } }, presenting: undoing) { session in
            Button("Cancelar", role: .cancel) {}
            Button("Deshacer") { Task { await undo(session) } }
        } message: { session in
            Text("\(counted(session.moves.count, String(localized: "elemento volverá"), String(localized: "elementos volverán"))) a \(KnownFolder.name(of: session.folder)).")
        }
        .alert(notice ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }) {}
    }

    private var name: String { KnownFolder.name(of: folder) }

    private var header: some View {
        let (title, line): (String, String?) = if needsPermission {
            (String(localized: "Brisa no puede ver \(name)"), String(localized: "Actívalo en Ajustes, en Archivos y carpetas."))
        } else if let problem { (String(localized: "No se puede ordenar"), problem) } else if let plan {
            if plan.moves.isEmpty { (String(localized: "Todo en su sitio"), String(localized: "No hay nada suelto que ordenar.")) }
            else {
                (String(localized: "\(mode == .files ? counted(plan.moves.count, String(localized: "archivo"), String(localized: "archivos")) : counted(plan.moves.count, String(localized: "proyecto"), String(localized: "proyectos"))) por ordenar"),
                 nil)
            }
        } else { (String(localized: "Mirando \(name)…"), nil) }
        return VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: title, line: line, isBusy: plan == nil && problem == nil) {
                HeaderTools(isDisabled: isWorking || (plan == nil && problem == nil)) { Task { await reload() } } tabs: {
                    if isDeveloper {
                        // Cada modo empieza en su carpeta. Aquí y no al cambiar `mode`: si no, borraría la que se elige desde fuera a la vez que el modo.
                        Segments(title: String(localized: "Qué ordenar"), options: [Organizer.Mode.files, .projects],
                                 selection: Binding { savedMode } set: { if $0 != savedMode { (savedMode, folderPath, outcome, stopped) = ($0, "", nil, []) } }) {
                            $0 == .files ? String(localized: "Archivos") : String(localized: "Proyectos")
                        }
                        .disabled(isWorking)
                    }
                }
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
        // En la ventana pequeña, con cinco, los nombres no cabrían en una fila.
        let count = places.count + 1, columns = isWide || count < 5 ? count : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            ForEach(places) { place in
                FolderButton(folder: place, size: .page, isChosen: place.url.isSamePlace(as: folder)) { choose(place.url) }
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
        let groups = plan.moves.byGroup.sorted { $0.name < $1.name }, largest = groups.map(\.moves.count).max() ?? 1
        if !groups.isEmpty {
            LazyVStack(spacing: 0) {
                ForEach(groups) { groupRows($0.name, $0.moves, largest) }
                if !plan.skipped.isEmpty { skippedRows(plan.skipped) }
            }
            .rowsCard().disabled(isWorking)
        } else if !plan.skipped.isEmpty { LazyVStack(spacing: 0) { skippedRows(plan.skipped) }.rowsCard() }
    }

    @ViewBuilder private func groupRows(_ group: String, _ moves: [OrganizerMove], _ largest: Int) -> some View {
        DisclosureRow(title: group, value: "\(moves.count)", share: isWide ? Share(value: Double(moves.count) / Double(largest)) : nil, isExpanded: $expanded.has(group)) {
            GroupCheckbox(title: String(localized: "Marcar \(group)"), ids: Set(moves.map(\.id)), selection: marked)
        } lead: {
            FolderGlyph()
        }
        if expanded.contains(group) {
            ForEach(moves) { ItemRow(name: $0.from.lastPathComponent, detail: $0.newName, url: $0.from, isOn: marked.has($0.id)) }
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

    private func choose(_ url: URL) { (folderPath, outcome, stopped) = (url.path, nil, []) }

    /// Repite el simulacro y, si algo ha cambiado, no mueve nada: lo desmarca y lo cuenta.
    private func organize() async {
        let folder = folder, mode = mode, chosen = chosen
        guard !isWorking, !chosen.isEmpty else { return }
        (outcome, stopped, isChecking) = (nil, [], true)
        let planned = await store.simulate(chosen)
        isChecking = false
        guard planned.skipped.isEmpty else {
            selection.subtract(planned.skipped.map(\.move.id))
            stopped = planned.skipped.map { .init(name: $0.move.from.lastPathComponent, message: $0.problem ?? "") }
            return AccessibilityNotification.Announcement(Self.stoppedText).post()
        }
        do {
            guard let applied = try await store.apply(planned.approved, in: folder) else { return notice = Self.busyText }
            outcome = .organized(applied, mode)
        } catch { notice = error.localizedDescription }
    }

    private func undo(_ session: OrganizerSession) async {
        (outcome, stopped) = (nil, [])
        do {
            // Nulo si el panel de la barra ya estaba ordenando.
            guard let restored = try await store.undo(session) else { return notice = Self.busyText }
            outcome = .undone(restored)
        } catch { notice = error.localizedDescription }
    }

    private static let busyText = String(localized: "Brisa ya está ordenando.")
    private static let stoppedText = String(localized: "No se ha movido nada: algo ha cambiado y lo he desmarcado. Mira cómo queda y vuelve a pulsar.")

    // MARK: Columna

    private var page: some View {
        Page(spacing: 20) {
            header
        } content: {
            folders
            if mode == .projects && plan?.moves.isEmpty == false {
                Notice(String(localized: "Mover un proyecto puede romper rutas guardadas, entornos virtuales de Python y proyectos recientes de tu editor."))
            }
            if let plan { proposal(plan) }
        }
    }

    private var column: some View {
        SideColumn(title: String(localized: "Qué va a pasar"), showsTitle: outcome == nil, isWorking: isWorking) {
            switch outcome {
            case .organized(let applied, let mode): result(applied.title(mode), isGood: applied.moved > 0, offersUndo: applied.moved > 0, failures: applied.failures)
            case .undone(let restored): result(restored.title, isGood: restored.moved > 0 && restored.failures.isEmpty, offersUndo: !restored.failures.isEmpty, failures: restored.failures, restored: restored)
            case nil: forecast
            }
        } footer: {
            if outcome != nil { ColumnButton(String(localized: "Listo"), .secondary) { outcome = nil } } else if plan?.moves.isEmpty == false {
                if chosen.isEmpty { ColumnHint(text: String(localized: "Marca lo que quieras ordenar")) } else {
                    ColumnButton(mode == .files ? String(localized: "Organizar \(counted(chosen.count, String(localized: "archivo"), String(localized: "archivos")))")
                        : String(localized: "Organizar \(counted(chosen.count, String(localized: "proyecto"), String(localized: "proyectos")))")) { Task { await organize() } }
                        .disabled(isWorking)
                }
            }
        }
    }

    @ViewBuilder private var forecast: some View {
        let chosen = chosen, moves = plan?.moves ?? []
        if !stopped.isEmpty {
            ColumnBox {
                Text(Self.stoppedText)
                FailureList(failures: stopped)
            }
        }
        if !chosen.isEmpty {
            Text(organizeTitle(chosen.map(\.group), mode: mode)).headline(.title)
            Text("Dentro de \(name). No se sobrescribe nada y se puede deshacer.").foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            let renamed = chosen.count(where: \.isRenamed), left = moves.count - chosen.count
            if renamed + left > 0 {
                VStack(spacing: 8) {
                    if renamed > 0 { ColumnLine(label: String(localized: "Cambian de nombre"), value: "\(renamed)") }
                    if left > 0 { ColumnLine(label: String(localized: "Sin marcar"), value: "\(left)") }
                }
            }
        } else if stopped.isEmpty {
            Text(plan != nil && moves.isEmpty ? String(localized: "Nada pendiente.") : String(localized: "Nada se mueve hasta que lo pulses.")).foregroundStyle(Palette.muted)
        }
        undoButton
    }

    @ViewBuilder private func result(_ title: String, isGood: Bool, offersUndo: Bool, failures: [String], restored: Organizer.Restored? = nil) -> some View {
        ColumnResult(title: title, hasGust: isGood) { if offersUndo { undoButton.padding(.top, 8) } }
        names(String(localized: "No se pudo mover:"), failures)
        if let restored {
            names(restored.missingTitle, restored.missing)
            if !restored.renamed.isEmpty {
                ColumnBox {
                    Text("Su nombre ya estaba ocupado:").lettering(.strong)
                    FailureList(failures: restored.renamed.map { .init(name: $0.old, message: String(localized: "Ahora se llama \($0.new)")) })
                }
            }
        }
    }

    @ViewBuilder private func names(_ title: String, _ names: [String]) -> some View {
        if !names.isEmpty {
            ColumnBox {
                Text(title).lettering(.strong).fixedSize(horizontal: false, vertical: true)
                FailureList(failures: names.map { .init(name: $0, message: "") })
            }
        }
    }

    @ViewBuilder private var undoButton: some View {
        if let last = store.last(in: folder) { Button("Deshacer lo último") { undoing = last }.buttonStyle(.pill).disabled(isWorking) }
    }
}
