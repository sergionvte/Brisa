import SwiftUI

struct AppsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var chosenID: InstalledApp.ID?
    @State private var uninstalling: InstalledApp?
    @State private var message: String?
    @FocusState private var isListFocused: Bool

    private var apps: [InstalledApp] { model.installed.filter { search.isEmpty || $0.name.localizedStandardContains(search) } }
    /// Brisa sale en la lista, pero no puede desinstalarse a sí misma.
    private func canChoose(_ app: InstalledApp) -> Bool { app.bundleID != Bundle.main.bundleIdentifier }

    var body: some View {
        let apps = apps, chosen = apps.first { $0.id == chosenID }
        ScrollViewReader { scroller in
            Page(spacing: 20) {
                if model.installed.isEmpty { PageHeader(title: String(localized: "Buscando apps…"), isBusy: true) } else {
                    PageHeader(title: counted(model.installed.count, String(localized: "app instalada"), String(localized: "apps instaladas")), line: String(localized: "Elige una app para desinstalarla"))
                }
            } content: {
                if apps.isEmpty && !search.isEmpty {
                    ContentUnavailableView.search(text: search).card()
                } else if !apps.isEmpty {
                    // Filas propias: `List` pinta la selección con el acento y no deja cambiarla.
                    LazyVStack(spacing: 0) { ForEach(apps) { row($0, isChosen: $0.id == chosenID) } }
                        .rowsCard()
                        .focusable().focusEffectDisabled().focused($isListFocused)
                        .overlay { if chosen == nil { KeyboardRing(isFocused: isListFocused, radius: 20) } }
                        .onMoveCommand { move($0, in: apps, scroller) }
                        .onKeyPress(.return) {
                            guard let chosen else { return .ignored }
                            uninstalling = chosen
                            return .handled
                        }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            // No depende de la búsqueda: así no salta mientras se escribe.
            if model.installed.contains(where: canChoose) {
                ActionBar(summary: chosen.map { $0.bytes > 0 ? "\($0.name), \($0.bytes.asSize)" : $0.name } ?? String(localized: "Ninguna elegida"),
                          isEnabled: chosen != nil) { uninstalling = chosen }
            }
        }
        .searchable(text: $search, prompt: "Buscar app")
        .onChange(of: search) { if !self.apps.contains(where: { $0.id == chosenID }) { chosenID = nil } }
        .task { await model.loadInstalled() }
        .sheet(item: $uninstalling) { app in UninstallSheet(app: app) { message = $0 }.themed() }
        .alert(message ?? "", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) {}
    }

    private func move(_ direction: MoveCommandDirection, in apps: [InstalledApp], _ scroller: ScrollViewProxy) {
        guard direction == .up || direction == .down else { return }
        let options = apps.filter(canChoose), step = direction == .down ? 1 : -1
        let index = options.firstIndex { $0.id == chosenID }.map { $0 + step } ?? (step > 0 ? 0 : options.count - 1)
        guard options.indices.contains(index) else { return }
        chosenID = options[index].id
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
                .onTapGesture { choose(app) }
                // A la vez, para que elegir no espere por si llega un segundo clic.
                .simultaneousGesture(TapGesture(count: 2).onEnded { uninstalling = app })
                .contextMenu { Button("Desinstalar…") { uninstall(app) } }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { choose(app) }
                .accessibilityAction(named: "Desinstalar…") { uninstall(app) }
        } else {
            content.foregroundStyle(Palette.muted).help("Brisa no puede desinstalarse a sí misma").accessibilityElement(children: .combine)
        }
    }

    private func choose(_ app: InstalledApp) {
        chosenID = app.id
        isListFocused = true
    }

    private func uninstall(_ app: InstalledApp) {
        choose(app)
        uninstalling = app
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
        if model.isOpen(app) { return String(localized: "\(app.name) está abierta. Ciérrala antes de desinstalarla.") }
        return (try? FileOperations.dryRun.trash(app.url)) == nil ? String(localized: "Brisa no tiene permiso para moverla. Arrástrala a la papelera desde Finder.") : nil
    }

    var body: some View {
        let problem = problem
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                Image(nsImage: Icons.icon(for: app.url.path)).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Desinstalar \(app.name)").headline(.title)
                    Text("Vista previa: todavía no se ha tocado nada. La app y lo que marques irán a la papelera.")
                        .foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(app.url.lastPathComponent).lettering(.strong)
                        Spacer(minLength: 0)
                        if app.bytes > 0 { Text(app.bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted) }
                    }
                    .padding(.trailing, 28).row()
                    BlockTitle(title: String(localized: "Restos")).padding(.horizontal, 8).padding(.top, 16).padding(.bottom, 4)
                    if let leftovers {
                        if leftovers.isEmpty { Text("No se han encontrado restos.").foregroundStyle(Palette.muted).row(minHeight: 36) }
                        ForEach(leftovers) { item in
                            ItemRow(name: item.url.deletingLastPathComponent().lastPathComponent + "/" + item.url.lastPathComponent,
                                    detail: item.mayHoldData ? String(localized: "Puede tener datos tuyos") : nil, isCaution: item.mayHoldData,
                                    bytes: item.bytes, url: item.url, isOn: $selection.has(item.id), indent: 0)
                        }
                    } else {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Buscando restos…").foregroundStyle(Palette.muted)
                        }
                        .row(minHeight: 36)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity).padding(.horizontal, -8).disabled(isWorking)
            if let problem { Notice(problem) }
            SheetButtons(action: String(localized: "Mover a la papelera"), isDisabled: leftovers == nil || isWorking || problem != nil) {
                isWorking = true
                Task {
                    let result = await model.uninstall(app, leftovers: (leftovers ?? []).filter { selection.contains($0.id) })
                    dismiss()
                    onFinish(result)
                }
            }
        }
        .sheetSurface()
        .task {
            let found = await model.leftovers(of: app)
            selection = Set(found.filter { !$0.mayHoldData }.map(\.id))
            leftovers = found
        }
    }
}
