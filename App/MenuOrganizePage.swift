import SwiftUI

/// Ordenar una carpeta conocida: se ve la propuesta, se confirma y se puede deshacer. El paso en el que va lo guarda
/// `OrganizerStore`, así que cerrar el panel no interrumpe nada.
struct MenuOrganizePage: View {
    @Environment(\.dismiss) private var dismiss
    let quick: OrganizerStore.Quick
    private let store = OrganizerStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turn: Double

    init(quick: OrganizerStore.Quick) {
        self.quick = quick
        // Al volver a abrir el panel, la racha ya está dibujada.
        _turn = State(initialValue: quick.step.hasGust ? 1 : 0)
    }

    private var name: String { quick.folder.name }

    var body: some View {
        VStack(spacing: 12) {
            MenuPageBar(title: name, isLocked: quick.step == .working || quick.step == .undoing) { store.reset() } trailing: {
                if offersLast, let last = store.undoable {
                    Button("Deshacer lo último", action: undo).buttonStyle(.inlinePill).fixedSize().disabled(store.isWorking)
                        .help("\(counted(last.moves.count, String(localized: "elemento volverá"), String(localized: "elementos volverán"))) a \(name).")
                }
            }
            page
        }
        // VoiceOver no ve que la página ha cambiado por dentro.
        .onChange(of: quick.step, initial: true) { AccessibilityNotification.Announcement(title).post() }
        .onChange(of: quick.step) { FinishGust.advance($turn, isDone: quick.step.hasGust, reduceMotion: reduceMotion) }
    }

    private var offersLast: Bool {
        switch quick.step {
        case .review, .empty: true
        default: false
        }
    }

    private var title: String {
        switch quick.step {
        case .reading: String(localized: "Mirando \(name)…")
        case .unreadable(_, needsPermission: true): String(localized: "Brisa no puede ver \(name)")
        case .unreadable: String(localized: "No se puede ordenar esta carpeta")
        case .empty: String(localized: "Todo en su sitio")
        case .review(let planned): destination(planned.approved)
        case .working: String(localized: "Ordenando \(name)…")
        case .done(let applied): applied.title(.files)
        case .notOrganized: String(localized: "No se pudo ordenar")
        case .undoing: String(localized: "Deshaciendo…")
        case .undone(let restored): restored.title
        case .notUndone: String(localized: "No todo ha podido volver")
        }
    }

    /// Cuántos son ya lo dice el botón.
    private func destination(_ moves: [OrganizerMove]) -> String {
        let folders = Set(moves.map(\.group)).count
        return folders == 0 ? String(localized: "No hay nada que se pueda mover") : folders > 1 ? String(localized: "Irán a \(folders) carpetas")
            : moves.count == 1 ? String(localized: "Irá a 1 carpeta") : String(localized: "Irán a 1 carpeta")
    }

    @ViewBuilder private var page: some View {
        switch quick.step {
        case .reading:
            // Casi siempre es un instante: solo se dibuja si tarda, para que no parpadee.
            Delayed { moment(String(localized: "Si macOS te pide permiso, acéptalo para continuar.")) { Waiting() } }
        case .working: moment(String(localized: "Puedes cerrar este panel.")) { Waiting() }
        case .undoing: moment { Waiting() }
        case .unreadable(_, needsPermission: true):
            moment(String(localized: "Actívalo en Ajustes, en Archivos y carpetas.")) { Stopped(symbol: "lock.fill") } buttons: {
                retry(prepare)
                wide(String(localized: "Abrir Ajustes"), .primary) { openPrivacySettings("Privacy_FilesAndFolders") }
            }
        case .unreadable(let reason, needsPermission: false): moment(reason) { Stopped() } buttons: { retry(prepare) }
        case .empty: moment(String(localized: "No hay nada suelto que ordenar.")) { FinishGust(turn: 1) }
        case .review(let planned): MenuReview(title: title, folder: quick.folder, planned: planned)
        case .done(let applied):
            moment((applied.session?.moves ?? []).byGroup.map { "\($0.name) \($0.moves.count)" }.formatted(.list(type: .and, width: .narrow))) {
                FinishGust(turn: turn, isPartial: !applied.failures.isEmpty)
            } details: {
                if !applied.failures.isEmpty { NameList(title: String(localized: "No se pudo mover:"), names: applied.failures) }
            } buttons: {
                wide(String(localized: "Deshacer"), action: undo).disabled(store.isWorking || store.undoable == nil)
                showInFinder
            }
        case .notOrganized(let reason):
            moment([String(localized: "Tus archivos siguen donde estaban."), reason].compactMap(\.self).joined(separator: " ")) { Stopped() } buttons: { retry(prepare) }
        case .undone(let restored):
            let isWhole = restored.failures.isEmpty && restored.missing.isEmpty
            moment(isWhole ? String(localized: "Las carpetas nuevas se quitan si quedan vacías.") : nil) {
                if quick.step.hasGust { FinishGust(turn: turn, isPartial: !isWhole) } else { Stopped() }
            } details: {
                if !restored.failures.isEmpty { NameList(title: String(localized: "No se pudo mover:"), names: restored.failures) }
                if !restored.missing.isEmpty { NameList(title: restored.missingTitle, names: restored.missing) }
                if !restored.renamed.isEmpty { NameList(title: String(localized: "Su nombre ya estaba ocupado:"), names: restored.renamedLines) }
            } buttons: {
                if !restored.failures.isEmpty { retry(undo) }
                showInFinder
            }
        case .notUndone(let reason): moment(reason) { Stopped() } buttons: { retry(undo) }
        }
    }

    private func prepare() { Task { await store.prepare(quick.folder) } }
    private func undo() { Task { await store.undoQuick() } }

    private func retry(_ action: @escaping () -> Void) -> some View { wide(String(localized: "Reintentar"), action: action).disabled(store.isWorking) }
    private func wide(_ title: String, _ kind: PillStyle.Kind = .secondary, action: @escaping () -> Void) -> some View { ColumnButton(title, kind, action: action) }
    private var showInFinder: some View {
        wide(String(localized: "Ver en Finder")) {
            NSWorkspace.shared.open(quick.folder.url)
            dismiss()
        }
    }

    /// Una racha, qué ha pasado y, siempre abajo, qué hacer. Si algo no cabe se desplaza.
    private func moment(_ line: String? = nil, @ViewBuilder mark: () -> some View, @ViewBuilder details: () -> some View = { EmptyView() }, @ViewBuilder buttons: () -> some View = { EmptyView() }) -> some View {
        let text = VStack(spacing: 20) {
            mark().accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(title).headline(.section)
                if let line { Text(line).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true) }
            }
            .multilineTextAlignment(.center).padding(.horizontal, 20)
            VStack(spacing: 8, content: details)
        }
        .frame(maxWidth: .infinity)
        return VStack(spacing: 12) {
            ViewThatFits(in: .vertical) {
                text
                ScrollView { text }.scrollBounceBehavior(.basedOnSize)
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 8, content: buttons)
        }
    }
}

private extension OrganizerStore.Quick.Step {
    /// Terminó y algo se movió.
    var hasGust: Bool {
        switch self {
        case .done: true
        case .undone(let restored): restored.moved > 0 || restored.failures.isEmpty
        default: false
        }
    }
}

// MARK: Propuesta

private struct MenuReview: View {
    @Environment(\.theme) private var theme
    @Environment(\.openInBrisa) private var open
    private let store = OrganizerStore.shared
    private let title: String
    private let folder: KnownFolder
    private let groups: [OrganizerGroup]
    private let skipped: [OrganizerStore.Planned]
    private let count: Int
    /// Lo que cambia de nombre se ve sin tener que buscarlo.
    @State private var expanded: Set<String>
    @State private var showsSkipped: Bool

    init(title: String, folder: KnownFolder, planned: [OrganizerStore.Planned]) {
        let approved = planned.approved
        (self.title, self.folder, groups, skipped) = (title, folder, approved.byGroup, planned.skipped)
        count = approved.count
        _showsSkipped = State(initialValue: skipped.count <= 3)
        _expanded = State(initialValue: Set(approved.byGroup.filter(\.hasRenames).map(\.name)))
    }

    var body: some View {
        let largest = Double(groups.map(\.moves.count).max() ?? 1)
        MenuHeading(title: title, line: store.isWorking ? String(localized: "Brisa ya está ordenando.") : String(localized: "No se sobrescribe nada y se puede deshacer."))
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
        ScrollView {
            LazyVStack(spacing: 0) {
                // Lo que no se hará, y por qué, antes que lo demás: al final habría que desplazarse para verlo.
                if !skipped.isEmpty { skippedBox.padding(.bottom, 8) }
                ForEach(groups) { group in
                    GroupButton(group: group, share: Double(group.moves.count) / largest, isExpanded: $expanded.has(group.name))
                    if expanded.contains(group.name) {
                        LazyVStack(spacing: 0) {
                            ForEach(group.moves) { FileRow(name: $0.from.lastPathComponent, note: $0.newName) }
                        }
                        .padding(.vertical, 6).background(theme.card, in: .rect(cornerRadius: 12, style: .continuous)).padding(.leading, 34).padding(.bottom, 4)
                    }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity)
        HStack(spacing: 8) {
            ColumnButton(String(localized: "Uno a uno…"), .secondary, action: chooseInWindow).help("Se abre en Brisa").frame(width: 122)
            ColumnButton(count == 1 ? String(localized: "Ordenar 1 archivo") : String(localized: "Ordenar \(count) archivos")) { Task { await store.confirm() } }
                .keyboardShortcut(.defaultAction).disabled(count == 0 || store.isWorking)
        }
    }

    private var skippedBox: some View {
        ColumnBox {
            Button { showsSkipped.toggle() } label: {
                HStack(spacing: 8) {
                    CautionIcon(size: 15)
                    Text(counted(skipped.count, String(localized: "se queda donde está"), String(localized: "se quedan donde están"))).lettering(.strong)
                    Spacer(minLength: 0)
                    Image(systemName: showsSkipped ? "chevron.down" : "chevron.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                }
            }
            .buttonStyle(BareStyle()).accessibilityValue(showsSkipped ? String(localized: "desplegado") : String(localized: "contraído"))
            if showsSkipped { FailureList(failures: skipped.map { .init(name: $0.move.from.lastPathComponent, message: $0.problem ?? "") }) }
        }
    }

    private func chooseInWindow() {
        folder.chooseInWindow()
        open(.organize)
    }
}

/// Fila que se despliega, sin animación.
private struct GroupButton: View {
    let group: OrganizerGroup
    let share: Double
    @Binding var isExpanded: Bool
    var body: some View {
        Button { isExpanded.toggle() } label: {
            HStack(spacing: 10) {
                FolderGlyph()
                Text(group.name).lettering(.strong).lineLimit(1)
                Spacer(minLength: 0)
                Share(value: share, width: 100)
                Text(group.moves.count, format: .number).lettering(.strong).frame(minWidth: 26, alignment: .trailing)
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 12)
            }
            .padding(.trailing, 4).frame(minHeight: 38)
        }
        .buttonStyle(BareStyle()).accessibilityValue(isExpanded ? String(localized: "desplegado") : String(localized: "contraído"))
        .accessibilityLabel(Text(verbatim: "\(group.name), \(counted(group.moves.count, String(localized: "archivo"), String(localized: "archivos")))"))
    }
}

private struct FileRow: View {
    let name: String
    let note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).truncationMode(.middle)
            if let note { Text(note).lettering(.caption).foregroundStyle(Palette.muted).truncationMode(.middle) }
        }
        .lineLimit(1).padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: note == nil ? 23 : 35)
        .help(name).accessibilityElement(children: .combine)
    }
}

// MARK: Piezas

/// Unos cuantos nombres; los demás se cuentan.
private struct NameList: View {
    let title: String
    let names: [String]
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CautionIcon(size: 15).frame(height: 16)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).lettering(.strong).fixedSize(horizontal: false, vertical: true)
                ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { Text($1).lineLimit(1).truncationMode(.middle).help($1) }
                if names.count > 3 { Text("y \(names.count - 3) más").help(names.dropFirst(3).prefix(30).joined(separator: "\n")) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12).background(Palette.cautionFill, in: .rect(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Todavía en marcha: la línea aún no se enrosca.
private struct Waiting: View {
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(spacing: 20) {
            Capsule().fill(theme.accent).frame(width: 106, height: 9)
            ProgressView().controlSize(.small)
        }
    }
}
/// No se ha podido.
private struct Stopped: View {
    var symbol: String?
    var body: some View {
        VStack(spacing: 14) {
            if let symbol { Image(systemName: symbol).font(.system(size: 28)) } else { CautionIcon(size: 28) }
            Capsule().fill(Palette.muted).frame(width: 150, height: 8)
        }
    }
}

private struct Delayed<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var isShown = false
    var body: some View {
        content.opacity(isShown ? 1 : 0).task {
            try? await Task.sleep(for: .milliseconds(200))
            isShown = true
        }
    }
}
