import SwiftUI

/// Ordenar una carpeta conocida: se ve la propuesta, se confirma y se puede deshacer. El paso en el que va lo guarda
/// `OrganizerStore`, así que cerrar el panel no interrumpe nada.
struct MenuOrganizePage: View {
    @Environment(\.dismiss) private var dismiss
    let quick: OrganizerStore.Quick
    private let store = OrganizerStore.shared

    private var name: String { quick.folder.name }

    var body: some View {
        VStack(spacing: 12) {
            MenuPageBar(title: name, icon: quick.folder.icon, isLocked: quick.step == .working || quick.step == .undoing) { store.reset() } trailing: {
                if offersLast, let last = store.undoable {
                    Button("Deshacer lo último", action: undo).buttonStyle(.inlinePill).fixedSize().disabled(store.isWorking)
                        .help("\(counted(last.moves.count, String(localized: "elemento volverá"), String(localized: "elementos volverán"))) a \(name).")
                }
            }
            page
        }
        // VoiceOver no ve que la página ha cambiado por dentro.
        .onChange(of: quick.step, initial: true) { AccessibilityNotification.Announcement(title).post() }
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
        case .review(let planned): PreviewText.organize(planned.approved.map(\.group), mode: .files).title
        case .working: String(localized: "Ordenando \(name)…")
        case .done(let applied): applied.moved == 1 ? String(localized: "1 archivo ordenado") : String(localized: "\(applied.moved) archivos ordenados")
        case .notOrganized: String(localized: "No se pudo ordenar")
        case .undoing: String(localized: "Deshaciendo…")
        case .undone(let restored):
            if !restored.failures.isEmpty { String(localized: "No todo ha podido volver") }
            else if restored.moved == 0 && !restored.missing.isEmpty { String(localized: "No quedaba nada que devolver") }
            else { String(localized: "Deshecho") }
        case .notUndone: String(localized: "No todo ha podido volver")
        }
    }

    @ViewBuilder private var page: some View {
        switch quick.step {
        case .reading:
            // Casi siempre es un instante: solo se dibuja si tarda, para que no parpadee.
            Delayed { FolderMark(title: title, line: String(localized: "Si macOS te pide permiso, acéptalo para continuar.")) { Spinner() }.padding(.top, 8) }
        case .working: FolderMark(title: title, line: String(localized: "Puedes cerrar este panel.")) { Spinner() }.padding(.top, 8)
        case .undoing: FolderMark(title: title) { Spinner() }.padding(.top, 8)
        case .unreadable(_, needsPermission: true):
            moment(String(localized: "Actívalo en Ajustes, en Archivos y carpetas.")) {
                Image(systemName: "lock.fill").font(.system(size: 22)).foregroundStyle(Palette.cautionIcon)
            } buttons: {
                Button("Abrir Ajustes") { openPrivacySettings("Privacy_FilesAndFolders") }.buttonStyle(.primaryPill)
                retry(prepare)
            }
        case .unreadable(let reason, needsPermission: false): moment(reason) { Caution() } buttons: { retry(prepare) }
        case .empty: moment(String(localized: "No hay nada suelto que ordenar.")) { Check() } buttons: {}
        case .review(let planned): MenuReview(title: title, folder: quick.folder, planned: planned)
        case .done(let applied):
            result {
                Check()
            } details: {
                if !applied.failures.isEmpty { NameList(title: String(localized: "No se pudo mover:"), names: applied.failures) }
                VStack(spacing: 0) {
                    ForEach((applied.session?.moves ?? []).byGroup) { group in
                        GroupLabel(name: group.name, count: group.moves.count).padding(.horizontal, 8)
                    }
                }
                .padding(6).menuListCard()
            } buttons: {
                wide(String(localized: "Deshacer"), undo).disabled(store.isWorking || store.undoable == nil)
                showInFinder
            }
        case .notOrganized(let reason):
            moment([String(localized: "Tus archivos siguen donde estaban."), reason].compactMap(\.self).joined(separator: " ")) { Caution() } buttons: { retry(prepare) }
        case .undone(let restored) where restored.failures.isEmpty && restored.missing.isEmpty:
            result(line: String(localized: "Las carpetas nuevas se quitan si quedan vacías.")) {} details: {} buttons: { showInFinder }
        case .undone(let restored):
            result {
                if !restored.failures.isEmpty { Caution() }
            } details: {
                if !restored.failures.isEmpty { NameList(title: String(localized: "No se pudo mover:"), names: restored.failures) }
                if !restored.missing.isEmpty { NameList(title: String(localized: "Ya no estaban donde los dejó Brisa:"), names: restored.missing) }
            } buttons: {
                if !restored.failures.isEmpty { wide(String(localized: "Reintentar"), undo).disabled(store.isWorking) }
                showInFinder
            }
        case .notUndone(let reason): moment(reason) { Caution() } buttons: { retry(undo) }
        }
    }

    private func prepare() { Task { await store.prepare(quick.folder) } }
    private func undo() { Task { await store.undoQuick() } }

    private func retry(_ action: @escaping () -> Void) -> some View { Button("Reintentar", action: action).buttonStyle(.pill).disabled(store.isWorking) }
    private func wide(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }.buttonStyle(.pill)
    }
    private var showInFinder: some View {
        wide(String(localized: "Ver en Finder")) {
            NSWorkspace.shared.open(quick.folder.url)
            dismiss()
        }
    }

    /// Solo la carpeta, su explicación y, justo debajo, qué hacer.
    private func moment(_ line: String, @ViewBuilder mark: () -> some View, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(spacing: 20) {
            FolderMark(title: title, line: line, mark: mark)
            HStack(spacing: 8, content: buttons).controlSize(.large)
        }
        .padding(.top, 8)
    }

    /// Cómo acabó, con sus listas. Si no caben se desplazan; los botones, siempre abajo.
    private func result(line: String? = nil, @ViewBuilder mark: () -> some View, @ViewBuilder details: () -> some View, @ViewBuilder buttons: () -> some View) -> some View {
        let lists = VStack(spacing: 8, content: details)
        return VStack(spacing: 20) {
            FolderMark(title: title, line: line, mark: mark)
            ViewThatFits(in: .vertical) {
                lists
                ScrollView { lists }.scrollBounceBehavior(.basedOnSize)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            HStack(spacing: 8, content: buttons).controlSize(.large)
        }
        .padding(.top, 8)
    }
}

// MARK: Propuesta

private struct MenuReview: View {
    @Environment(\.openInBrisa) private var open
    private let store = OrganizerStore.shared
    private let title: String
    private let folder: KnownFolder
    private let groups: [OrganizerGroup]
    private let skipped: [OrganizerStore.Planned]
    private let count: Int
    private let renamed: Int
    /// Lo que cambia de nombre se ve sin tener que buscarlo.
    @State private var expanded: Set<String>
    @State private var showsSkipped: Bool

    init(title: String, folder: KnownFolder, planned: [OrganizerStore.Planned]) {
        let approved = planned.approved
        (self.title, self.folder, groups, skipped) = (title, folder, approved.byGroup, planned.skipped)
        (count, renamed) = (approved.count, approved.count(where: \.isRenamed))
        _showsSkipped = State(initialValue: skipped.count <= 3)
        _expanded = State(initialValue: Set(approved.byGroup.filter(\.hasRenames).map(\.name)))
    }

    var body: some View {
        MenuHeading(title: title, line: String(localized: "Dentro de \(folder.name). No se sobrescribe nada."))
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
        ScrollView {
            LazyVStack(spacing: 0) {
                // Lo que no se hará, y por qué, antes que lo demás: al final habría que desplazarse para verlo.
                if !skipped.isEmpty {
                    GroupButton(isExpanded: $showsSkipped) {
                        HStack(spacing: 10) {
                            CautionIcon(size: 15).frame(width: 26)
                            Text(skippedText).lettering(.strong)
                            Spacer(minLength: 0)
                        }
                    }
                    if showsSkipped { ForEach(skipped, id: \.move.id) { FileRow(name: $0.move.from.lastPathComponent, note: $0.problem) } }
                }
                ForEach(groups) { group in
                    GroupButton(isExpanded: $expanded.has(group.name)) { GroupLabel(name: group.name, count: group.moves.count) }
                        .accessibilityLabel(Text(verbatim: "\(group.name), \(counted(group.moves.count, String(localized: "archivo"), String(localized: "archivos")))"))
                    if expanded.contains(group.name) {
                        ForEach(group.moves) { move in
                            FileRow(name: move.from.lastPathComponent, note: move.isRenamed ? String(localized: "Se llamará \(move.to.lastPathComponent)") : nil)
                        }
                        Color.clear.frame(height: 4)
                    }
                }
            }
            .padding(6)
        }
        .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity).menuListCard()
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if store.isWorking { Text("Brisa ya está ordenando.") } else {
                        if renamed > 0 { Text(counted(renamed, String(localized: "cambiará de nombre"), String(localized: "cambiarán de nombre"))) }
                        if !skipped.isEmpty { Text(skippedText) }
                    }
                }
                .foregroundStyle(Palette.soft).lineLimit(1)
                Spacer(minLength: 0)
                Button("Elegir uno a uno…", action: chooseInWindow).buttonStyle(LinkPillStyle()).help("Se abre en Brisa")
            }
            .padding(.horizontal, 4)
            Button { Task { await store.confirm() } } label: {
                Text(count == 1 ? String(localized: "Ordenar 1 archivo") : String(localized: "Ordenar \(count) archivos")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.primaryPill).keyboardShortcut(.defaultAction).disabled(count == 0 || store.isWorking)
        }
    }

    private var skippedText: String { counted(skipped.count, String(localized: "se saltará"), String(localized: "se saltarán")) }

    private func chooseInWindow() {
        UserDefaults.standard.set(Organizer.Mode.files.rawValue, forKey: "organizeMode")
        UserDefaults.standard.set(folder.url.path, forKey: "organizeFolder")
        open(.organize)
    }
}

/// Fila que se despliega, sin animación.
private struct GroupButton<Label: View>: View {
    @Binding var isExpanded: Bool
    @ViewBuilder let label: Label
    var body: some View {
        Button { isExpanded.toggle() } label: {
            HStack(spacing: 10) {
                label
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
                    .frame(width: 12).accessibilityHidden(true)
            }
            .row(minHeight: 34)
        }
        .buttonStyle(BareStyle()).accessibilityValue(isExpanded ? String(localized: "desplegado") : String(localized: "contraído"))
    }
}

private struct GroupLabel: View {
    let name: String
    let count: Int
    var body: some View {
        HStack(spacing: 10) {
            FolderGlyph()
            Text(name).lettering(.strong).lineLimit(1)
            Spacer(minLength: 0)
            Text(count, format: .number).monospacedDigit().foregroundStyle(Palette.muted)
        }
        .frame(minHeight: 34).accessibilityElement(children: .combine)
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
        .lineLimit(1).padding(.leading, 44).padding(.trailing, 8)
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
                Text(title).lettering(.strong)
                ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { Text($1).lineLimit(1).truncationMode(.middle).help($1) }
                if names.count > 3 { Text("y \(names.count - 3) más").help(names.dropFirst(3).prefix(30).joined(separator: "\n")) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12).background(Palette.cautionFill, in: .rect(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Texto pulsable alineado con el borde, sin cápsula.
private struct LinkPillStyle: ButtonStyle {
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.lettering(.strong).lineLimit(1).fixedSize().underline(isHovering).frame(minHeight: 28)
            .opacity(configuration.isPressed ? 0.7 : 1).contentShape(.rect).contentShape(.focusEffect, .rect(cornerRadius: 6)).onHover { isHovering = $0 }
    }
}

private struct Check: View { var body: some View { Image(systemName: "checkmark").font(.system(size: 24, weight: .bold)) } }
private struct Caution: View { var body: some View { CautionIcon(size: 24) } }
private struct Spinner: View { var body: some View { ProgressView().controlSize(.small) } }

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
