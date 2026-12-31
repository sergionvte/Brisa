import SwiftUI

struct AppsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var chosenID: InstalledApp.ID?
    @State private var outcome: UninstallOutcome?
    @FocusState private var isListFocused: Bool

    private var apps: [InstalledApp] { model.installed.filter { search.isEmpty || $0.name.localizedStandardContains(search) } }
    /// Brisa sale en la lista, pero no puede desinstalarse a sí misma.
    private func canChoose(_ app: InstalledApp) -> Bool { app.bundleID != Bundle.main.bundleIdentifier }

    var body: some View {
        let apps = apps, chosen = apps.first { $0.id == chosenID }
        HStack(spacing: 0) {
            ScrollViewReader { scroller in list(apps, chosen, scroller) }
            UninstallColumn(app: chosen, outcome: $outcome) { if chosenID == $0 { chosenID = nil } }.id(chosen?.id)
        }
        .onChange(of: search) { if !self.apps.contains(where: { $0.id == chosenID }) { chosenID = nil } }
        .task { await model.loadInstalled() }
    }

    private func list(_ apps: [InstalledApp], _ chosen: InstalledApp?, _ scroller: ScrollViewProxy) -> some View {
        Page(spacing: 20) {
            let isLooking = model.installed.isEmpty
            VStack(alignment: .leading, spacing: 12) {
                PageHeader(title: isLooking ? String(localized: "Buscando apps…") : counted(model.installed.count, String(localized: "app instalada"), String(localized: "apps instaladas")), isBusy: isLooking) { AppsTabs() }
                SearchField(prompt: "Buscar app", text: $search)
            }
        } content: {
            if apps.isEmpty && !search.isEmpty {
                ContentUnavailableView.search(text: search).card()
            } else if !apps.isEmpty {
                // Filas propias: `List` pinta la selección con el acento y no deja cambiarla.
                LazyVStack(spacing: 0) { ForEach(apps) { row($0, isChosen: $0.id == chosenID).transition(Wind.leaving(0, isAsked: $0.id == model.leaving)) } }
                    .rowsCard()
                    .focusable().focusEffectDisabled().focused($isListFocused)
                    .overlay { if chosen == nil { KeyboardRing(isFocused: isListFocused, radius: 20) } }
                    .onMoveCommand { move($0, in: apps, scroller) }
            }
        }
    }

    private func move(_ direction: MoveCommandDirection, in apps: [InstalledApp], _ scroller: ScrollViewProxy) {
        guard direction == .up || direction == .down else { return }
        let options = apps.filter(canChoose), step = direction == .down ? 1 : -1
        let index = options.firstIndex { $0.id == chosenID }.map { $0 + step } ?? (step > 0 ? 0 : options.count - 1)
        guard options.indices.contains(index) else { return }
        (chosenID, outcome) = (options[index].id, nil)
        scroller.scrollTo(options[index].id)
    }

    @ViewBuilder private func row(_ app: InstalledApp, isChosen: Bool) -> some View {
        let content = HStack(spacing: 12) {
            Image(nsImage: Icons.icon(for: app.url.path)).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
            Text(app.name).lettering(.strong).lineLimit(1)
            Spacer(minLength: 0)
            if app.bytes > 0 { Text(app.bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted) }
            Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).opacity(isChosen ? 1 : 0).accessibilityHidden(true)
        }
        .row(minHeight: 48, isChosen: isChosen)
        if canChoose(app) {
            content
                .overlay { if isChosen { KeyboardRing(isFocused: isListFocused, radius: 10) } }
                .onClick { choose(app) }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { choose(app) }
        } else {
            content.foregroundStyle(Palette.muted).help("Brisa no puede desinstalarse a sí misma").accessibilityElement(children: .combine)
        }
    }

    private func choose(_ app: InstalledApp) {
        (chosenID, outcome) = (app.id, nil)
        isListFocused = true
    }
}

/// Lo que deja una app y qué pasaría al quitarla. Todo va a la papelera.
private struct UninstallColumn: View {
    @Environment(AppModel.self) private var model
    let app: InstalledApp?
    @Binding var outcome: UninstallOutcome?
    let onRemoved: (InstalledApp.ID) -> Void
    @State private var leftovers: [Leftover]?
    @State private var selection: Set<URL> = []
    @State private var isWorking = false
    @State private var isOpen = false
    @State private var isAllowed = true
    /// El simulacro ha encontrado algo que no se podría mover: no se ha tocado nada.
    @State private var stopped: [String] = []

    var body: some View {
        SideColumn(title: String(localized: "Qué va a pasar"), showsTitle: outcome == nil, isWorking: isWorking) {
            if let outcome { result(outcome) } else if let app { forecast(app) } else { Text("Nada se borra hasta que lo pulses.").foregroundStyle(Palette.muted) }
        } footer: {
            if outcome != nil { ColumnButton(String(localized: "Listo"), .secondary) { outcome = nil } } else if let app {
                if app.bytes > 0, let leftovers {
                    ColumnLine(label: String(localized: "En total"), value: (app.bytes + leftovers.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.bytes }).asSize)
                }
                ColumnButton(String(localized: "Mover a la papelera")) { Task { await uninstall(app) } }.disabled(leftovers == nil || isWorking || isOpen || !isAllowed)
            } else { ColumnHint(text: String(localized: "Elige una app para desinstalarla")) }
        }
        .task {
            guard let app else { return }
            (isOpen, isAllowed) = (model.isOpen(app), (try? FileOperations.dryRun.trash(app.url)) != nil)
            let found = await model.leftovers(of: app)
            selection = Set(found.filter { !$0.mayHoldData }.map(\.id))
            leftovers = found
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in checkOpen() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in checkOpen() }
    }

    private func checkOpen() { if let app { isOpen = model.isOpen(app) } }

    @ViewBuilder private func forecast(_ app: InstalledApp) -> some View {
        Text("\(app.name) irá a la papelera").lettering(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        Text("El espacio se libera cuando la vacíes.").foregroundStyle(Palette.muted)
        if isOpen {
            ColumnBox {
                Text("\(app.name) está abierta. Ciérrala antes de desinstalarla.")
                Button("Cerrar \(app.name)") { model.quit(app) }.buttonStyle(.pill)
            }
        } else if !isAllowed { ColumnBox { Text("Brisa no tiene permiso para moverla. Arrástrala a la papelera desde Finder.") } }
        if !stopped.isEmpty {
            ColumnBox {
                Text("No se ha borrado nada: esto no se puede mover y lo he desmarcado.")
                FailureList(failures: stopped.map { .init(name: $0, message: "") })
            }
        }
        if app.bytes > 0 { ColumnLine(label: String(localized: "La app"), value: app.bytes.asSize) }
        VStack(alignment: .leading, spacing: 10) {
            Text("Restos").lettering(.strong).accessibilityAddTraits(.isHeader)
            if let leftovers {
                if leftovers.isEmpty { Text("No se han encontrado restos.").foregroundStyle(Palette.muted) }
                ForEach(leftovers) { LeftoverRow(item: $0, isOn: $selection.has($0.id)) }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Buscando restos…").foregroundStyle(Palette.muted)
                }
            }
        }
        .disabled(isWorking)
    }

    @ViewBuilder private func result(_ outcome: UninstallOutcome) -> some View {
        ColumnResult(title: outcome.title, hasGust: outcome.isDone) { if let line = outcome.line { Text(line) } }
        if !outcome.failures.isEmpty {
            ColumnBox {
                Text("No se pudo mover:").lettering(.strong)
                FailureList(failures: outcome.failures.map { .init(name: $0, message: "") })
            }
        }
    }

    /// Repite el simulacro y, si algo no se pudiera mover, no toca nada.
    private func uninstall(_ app: InstalledApp) async {
        guard !isWorking else { return }
        let chosen = (leftovers ?? []).filter { selection.contains($0.id) }
        (isWorking, stopped) = (true, [])
        defer { isWorking = false }
        let problems = await model.uninstallProblems(app, leftovers: chosen)
        guard problems.isEmpty else {
            selection.subtract(problems.map(\.id))
            return stopped = problems.map(\.url.lastPathComponent)
        }
        let done = await model.uninstall(app, leftovers: chosen)
        outcome = done
        if done.isDone { onRemoved(app.id) }
    }
}

private struct LeftoverRow: View {
    let item: Leftover
    @Binding var isOn: Bool
    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).fixedSize(horizontal: false, vertical: true)
                    if item.mayHoldData { CautionLine(text: String(localized: "Puede tener datos tuyos")) }
                }
                Spacer(minLength: 0)
                Text(item.bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted).fixedSize()
            }
        }
        .help(item.url.path)
        .contextMenu { Button("Mostrar en Finder") { reveal() } }
        .accessibilityAction(named: "Mostrar en Finder") { reveal() }
    }
    private func reveal() { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
}

private extension Leftover {
    /// Qué es, según dónde lo guarda macOS. La ruta entera se ve al dejar el puntero encima.
    var title: String {
        switch url.deletingLastPathComponent().lastPathComponent {
        case "Caches": String(localized: "Cachés")
        case "Logs": String(localized: "Registros")
        case "Preferences": String(localized: "Preferencias")
        case "Saved Application State": String(localized: "Ventanas que tenía abiertas")
        case "HTTPStorages": String(localized: "Cookies")
        case "WebKit": String(localized: "Datos de páginas web")
        case "Containers": String(localized: "Datos de la app")
        case "Application Support": String(localized: "Archivos de la app")
        default: url.lastPathComponent
        }
    }
}
