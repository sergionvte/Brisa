import AppKit
import Observation

/// Las notas del borde: se guardan en este Mac y, si se pide, se mantienen iguales a las de una carpeta de Notas.
/// Si Notas está cerrada, Brisa le hace visitas breves: la abre escondida al abrir una nota o tras guardar cambios, y la cierra enseguida.
/// Mientras funciona sale en el Dock y macOS no deja evitarlo. Si la tiene abierta la persona, se mira de vez en cuando.
@MainActor @Observable final class NotesStore {
    static let shared = NotesStore(file: .applicationSupportDirectory.appending(path: "Brisa/notas.json"))

    enum Status: Equatable { case idle, working, failed(NotesApp.Failure) }

    private(set) var book = NoteBook()
    private(set) var status = Status.idle
    var isSyncing: Bool { didSet { if isSyncing != oldValue { syncingChanged() } } }
    /// Nulo hasta que se crea o encuentra la carpeta propia.
    private(set) var folder: NotesApp.Folder?
    private(set) var folders: [NotesApp.Folder] = []

    /// Lo último escrito aún no está en el disco.
    private(set) var isUnsaved = false
    /// Las notas estaban dañadas: aquí ha quedado el archivo tal como estaba.
    private(set) var damaged: URL?

    /// La nota abierta.
    private(set) var openID: Note.ID?

    @ObservationIgnored private let file: SavedFile
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var isLoaded = false
    /// Lo que hay en el archivo, para no reescribir lo mismo tras cada consulta.
    @ObservationIgnored private var saved: NoteBook?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var closing: Task<Void, Never>?
    @ObservationIgnored private var current: Task<Void, Never>?
    @ObservationIgnored private var lastSync = Date.distantPast
    @ObservationIgnored private var lastSent = Date.distantPast
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var looksAtBoxes = false
    @ObservationIgnored private var redrawn: [Note.ID: Int] = [:]
    /// Se ha estado en Notas desde la última consulta: puede haber cambios.
    @ObservationIgnored private var wasVisited = false
    @ObservationIgnored private var visits: [NSObjectProtocol] = []
    @ObservationIgnored private var lastActivity = Date.now
    /// Notas estaba cerrada y la abrió Brisa. Se apunta por si Brisa se reinicia antes de cerrarla.
    @ObservationIgnored private var opened: NSRunningApplication? {
        didSet { defaults.set(opened.map { Int($0.processIdentifier) } ?? 0, forKey: "notesOpened") }
    }

    init(file: URL) {
        self.file = SavedFile(file)
        isSyncing = defaults.bool(forKey: "notesSync")
        folder = defaults.data(forKey: "notesFolder").flatMap { try? JSONDecoder().decode(NotesApp.Folder.self, from: $0) }
    }

    // MARK: En este Mac

    func load() {
        guard !isLoaded else { return }
        isLoaded = true
        // La abrió Brisa antes de reiniciarse: sigue siendo cosa suya cerrarla.
        if let running = Self.running, Int(running.processIdentifier) == defaults.integer(forKey: "notesOpened") {
            opened = running
            closeNotesSoon()
        }
        if let found = file.read(NoteBook.self, rescue: NoteBook.rescued) { book = found }
        damaged = file.copy
        if damaged == nil { saved = book }
        book.usePlainBreaks()
        // Las rescatadas, al disco ya: el archivo dañado está aparte.
        if damaged != nil { save() }
        if isSyncing && book.hasWork { sendSoon(after: 10) }
    }

    /// Entrar en Notas y volver es lo que suele traer cambios: avisa macOS, sin preguntar cada poco.
    func watchVisits() {
        guard visits.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        visits = [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification].map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notice in
                let app = notice.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == NotesApp.bundleID else { return }
                MainActor.assumeIsolated { self?.visited(isLeaving: name == NSWorkspace.didDeactivateApplicationNotification) }
            }
        }
    }
    private func visited(isLeaving: Bool) {
        // Si la abrió Brisa, ahora la usa alguien: ya no es cosa suya cerrarla.
        if !isLeaving { opened = nil }
        guard isSyncing else { return }
        (wasVisited, looksAtBoxes) = (true, true)
        if isLeaving { sendSoon(after: 0.3, onlyIfOpen: true) } else if openID != nil { watch() }
    }

    func save() { save(isLastTry: false) }
    private func save(isLastTry: Bool) {
        saving?.cancel()
        saving = nil
        guard isLoaded, book != saved else { return }
        do {
            try file.write(book)
            saved = book
            if isUnsaved { isUnsaved = false }
        } catch {
            // Con el siguiente cambio se vuelve a intentar y, por si no lo hay, una vez más sola.
            (saved, isUnsaved) = (nil, true)
            if !isLastTry { saveSoon(after: 30, isLastTry: true) }
        }
    }
    func forgetDamaged() { damaged = nil }
    private func saveSoon(after seconds: Double = 2, isLastTry: Bool = false) {
        // Lo que espera tras un fallo no retrasa lo nuevo.
        if isUnsaved { saving?.cancel() } else if saving != nil { return }
        saving = Task { [weak self] in
            // Al cerrar la nota se guarda ya; mientras se escribe basta con esto, y el disco trabaja menos.
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.save(isLastTry: isLastTry) }
        }
    }

    func add() -> Note.ID {
        book.dropBlank()
        return book.add()
    }
    func edit(_ id: Note.ID, _ change: (inout Note.Content) -> Void) {
        guard var content = book[id]?.content else { return }
        let before = content.text
        change(&content)
        book.edit(id, content)
        attended()
        saveSoon()
        // Sin Notas abierta se espera a una pausa larga, para no abrirla a cada frase; al cerrar la nota se envía ya.
        if isSyncing { sendSoon(after: Self.running == nil ? 20 : NoteText.onlyMarksDiffer(before, content.text) ? 0.4 : 2) }
    }
    func paint(_ id: Note.ID, _ tint: Note.Tint) {
        book.paint(id, tint)
        saveSoon()
    }
    func paint(_ id: Note.ID, emoji: String) {
        book.paint(id, emoji: emoji)
        saveSoon()
    }
    func move(_ id: Note.ID, to row: Int) {
        book.move(id, to: row)
        save()
    }
    func remove(_ id: Note.ID) {
        book.remove(id)
        save()
        if isSyncing { sync() }
    }

    func opened(_ id: Note.ID) {
        (openID, lastActivity, looksAtBoxes) = (id, .now, true)
        book.dropBlank(except: id)
        guard isSyncing else { return }
        sync()
        watch()
    }
    /// El puntero ha llegado a la nota o se está escribiendo.
    func attended() {
        lastActivity = .now
        guard isSyncing, openID != nil, watching == nil else { return }
        // Una nota fijada puede llevar horas a la vista: al volver a ella se pone al día.
        if isOpenByPerson { watch() } else if current == nil, Date.now.timeIntervalSince(lastSync) > 300 { sync() }
    }
    /// Con Notas abierta por la persona, preguntar no cuesta nada. Nunca la abre: al cerrarla, se acaba.
    private func watch() {
        watching?.cancel()
        watching = Task { [weak self] in
            while let self, !Task.isCancelled, isOpenByPerson {
                // Cada 3 segundos con Notas delante, cada 10 al usar la nota y cada minuto si está olvidada.
                let isInFront = Self.running?.isActive == true, isActive = isInFront || Date.now.timeIntervalSince(lastActivity) < 120
                try? await Task.sleep(for: .seconds(isInFront ? 3 : isActive ? 10 : 60), tolerance: .seconds(isActive ? 1 : 10))
                if !Task.isCancelled, isOpenByPerson { sync() }
            }
            if !Task.isCancelled { self?.watching = nil }
        }
    }
    func closed() {
        openID = nil
        watching?.cancel()
        watching = nil
        book.dropBlank()
        save()
        if isSyncing && book.hasWork { sync() }
    }

    /// Al asomarse al borde: solo si Notas ya está abierta, se ha usado o falta algo por llevarle, para no abrirla por pasar cerca.
    func glanced() {
        guard isSyncing, status != .failed(.notAllowed) || Self.running != nil else { return }
        let since = Date.now.timeIntervalSince(lastSync)
        if wasVisited || since > 3 && Self.running != nil || since > 60 && book.hasWork { sync() }
    }

    func stop() {
        visits.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        visits = []
        for task in [sending, watching, closing] { task?.cancel() }
        openID = nil
        save()
        closeNotes()
    }

    // MARK: Con Notas

    private var isOpenByPerson: Bool { opened == nil && Self.running != nil }
    private static var boxes: NotesApp.Boxes {
        if !NotesBoxes.isAllowed { return .unavailable }
        if (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true { return .locked }
        return running?.isActive == true ? .shown : .free
    }
    private static var running: NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: NotesApp.bundleID).first }

    private func syncingChanged() {
        defaults.set(isSyncing, forKey: "notesSync")
        load()
        status = .idle
        if isSyncing { sync() } else {
            for task in [sending, watching] { task?.cancel() }
            // Siguen aquí y recuerdan su copia: al volver a encenderlo no se duplican.
            closeNotesSoon()
        }
    }

    func choose(_ new: NotesApp.Folder?) {
        guard new != folder || new == nil else { return }
        Task {
            // Antes de irse, que la carpeta de ahora reciba lo que falte.
            sync()
            await current?.value
            book.leaveFolder()
            remember(new)
            save()
            sync()
        }
    }
    private func remember(_ new: NotesApp.Folder?) {
        folder = new
        defaults.set(new.flatMap { try? JSONEncoder().encode($0) }, forKey: "notesFolder")
    }

    func loadFolders() async {
        guard isSyncing, folders.isEmpty else { return }
        await openNotes()
        // Apple no dice cuál es la de las borradas; se reconoce por el nombre.
        let trash = ["Recently Deleted", "Eliminado", "Eliminadas", "Eliminados", "Eliminadas recientemente", "Eliminados recientemente"]
        if let all = await inBackground(.userInitiated, { try? NotesApp.folders() }) { folders = all.filter { !trash.contains($0.name) } }
        closeNotesSoon()
    }

    /// `onlyIfOpen`: al salir de Notas para cerrarla, no hay que volver a abrirla.
    private func sendSoon(after seconds: Double, onlyIfOpen: Bool = false) {
        sending?.cancel()
        sending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled, !onlyIfOpen || Self.running != nil || self?.book.hasWork == true { self?.sync() }
        }
    }

    /// Nunca dos a la vez: la que llega durante otra espera a que acabe.
    func sync() {
        guard isSyncing else { return }
        guard current == nil else { return sendSoon(after: 1) }
        // Lo que esperaba turno va en esta.
        sending?.cancel()
        status = .working
        wasVisited = Self.running?.isActive == true
        current = Task {
            let isNewVisit = await openNotes()
            do {
                try await exchange()
                status = .idle
                failures = 0
            } catch {
                status = .failed(error as? NotesApp.Failure ?? .noAnswer)
                failures += 1
            }
            lastSync = .now
            current = nil
            save()
            // Notas no contestó y queda algo por llevar: tres intentos más, cada vez más separados.
            if status == .failed(.noAnswer), book.hasWork, failures <= 3 { sendSoon(after: [15, 60, 300][failures - 1]) }
            // Recién abierta, Notas aún no ha traído de iCloud lo del iPhone: se mira otra vez antes de irse.
            if isNewVisit, status == .idle { lookAgain() } else { closeNotesSoon() }
        }
    }

    private func exchange() async throws {
        let folder: NotesApp.Folder
        if let known = self.folder { folder = known } else {
            folder = try await Self.background { try NotesApp.ownFolder(named: "Brisa") }
            remember(folder)
        }
        let listing = try await Self.background { try NotesApp.list(folder.id) }, boxes = Self.boxes, looking = Set(toLookAt(boxes))
        let wanted = looking.union(book.toRead(listing, seesBoxes: boxes == .shown || boxes == .free))
        let read = try await Self.background { try NotesApp.read(Array(wanted), looking: looking, boxes: boxes) }
        guard isSyncing else { return }
        let before = book, untitled = String(localized: "Nota")
        var after = book
        after.merge(listing, read: read, untitled: untitled) { title in title.isEmpty ? String(localized: "Copia") : String(localized: "\(title) (copia)") }
        if after != before { book = after }
        // Las que se enviaron con las casillas dibujadas se cambian por casillas de verdad: tres intentos cada vez que se abre Notas.
        let drawn = Self.boxes == .free ? book.drawn.filter { redrawn[$0.id, default: 0] < 3 } : []
        for note in drawn { redrawn[note.id, default: 0] += 1 }
        for note in book.pending + drawn {
            let content = note.content, link = note.link, boxes = Self.boxes
            if link == nil {
                // En el disco antes de pedirlo: si Notas la crea y no contesta, o Brisa se cierra, se sabrá que es esta.
                book.willCreate(note.id, content)
                save()
            }
            let remote = try await Self.background {
                if let link { try NotesApp.update(link, to: content, untitled: untitled, boxes: boxes) } else { try NotesApp.create(content, in: folder.id, untitled: untitled, boxes: boxes) }
            }
            if let remote {
                book.sent(note.id, content, as: remote)
                lastSent = .now
            }
        }
        for id in book.deleted {
            try await Self.background { try NotesApp.delete(id, from: folder.id) }
            book.deletedRemotely(id)
            lastSent = .now
        }
    }

    /// Marcar una casilla en Notas no cambia la fecha de la nota: hay que mirarlas. Solo las de la nota abierta, al abrirla y al volver
    /// de Notas, porque para verlas hay que ponerla delante allí. Si la persona ya la tiene delante, mirar no mueve nada.
    /// También las que aún no se han mirado nunca, para saber qué se puede hacer con su formato.
    private func toLookAt(_ boxes: NotesApp.Boxes) -> [String] {
        guard boxes == .shown || boxes == .free && looksAtBoxes else { return [] }
        if boxes == .free { looksAtBoxes = false }
        guard let openID, let note = book[openID], !note.isPending, let link = note.link, note.isReadOnly || link.freedom == nil || link.isDrawn == false && NoteText.hasBoxes(note.content.text) else { return [] }
        return [link.id]
    }

    private static func background<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await inBackground(.userInitiated) { Result { try work() } }.get()
    }

    func showInNotes(_ id: Note.ID) {
        guard let link = book[id]?.link else { return }
        opened = nil
        Task { await inBackground(.userInitiated) { try? NotesApp.show(link.id) } }
    }

    /// Verdadero si estaba cerrada y la ha abierto Brisa ahora.
    @discardableResult private func openNotes() async -> Bool {
        closing?.cancel()
        guard Self.running == nil, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: NotesApp.bundleID) else { return false }
        let options = NSWorkspace.OpenConfiguration()
        (options.activates, options.hides, options.addsToRecentItems) = (false, true, false)
        // Otra ocasión para las que no se pudieron convertir.
        redrawn = [:]
        opened = try? await NSWorkspace.shared.openApplication(at: url, configuration: options)
        return opened != nil
    }
    private func lookAgain() {
        closing?.cancel()
        closing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8), tolerance: .seconds(1))
            guard !Task.isCancelled, let self, opened != nil else { return }
            looksAtBoxes = true
            sync()
        }
    }
    /// Si acaba de recibir cambios, se le da medio minuto para que los lleve a iCloud.
    private func closeNotesSoon() {
        closing?.cancel()
        guard opened != nil else { return }
        let wait = max(2, 30 - Date.now.timeIntervalSince(lastSent))
        closing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(1))
            if !Task.isCancelled { self?.closeNotes() }
        }
    }
    /// Solo si la abrió Brisa y sigue escondida: si se ve, es que alguien la está usando.
    private func closeNotes() {
        if let opened, !opened.isTerminated, opened.isHidden { opened.terminate() }
        opened = nil
    }
}
