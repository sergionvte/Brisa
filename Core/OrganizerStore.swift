import Foundation
import Observation

/// Carpetas con nombre propio: en el idioma de la app, porque en disco se llaman «Downloads».
struct KnownFolder: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case downloads, desktop, documents, developer, other }
    let name: String
    let url: URL
    var kind = Kind.other
    var id: URL { url }

    /// Las que se ofrecen también desde la barra de menús.
    static let quick = [KnownFolder(name: String(localized: "Descargas"), url: .downloadsDirectory, kind: .downloads),
                        KnownFolder(name: String(localized: "Escritorio"), url: .desktopDirectory, kind: .desktop),
                        KnownFolder(name: String(localized: "Documentos"), url: .documentsDirectory, kind: .documents)]
    static let developer = KnownFolder(name: "Developer", url: .homeDirectory.appending(path: "Developer"), kind: .developer)

    static func name(of folder: URL) -> String {
        (quick + [developer]).first { $0.url.isSamePlace(as: folder) }?.name ?? FileManager.default.displayName(atPath: folder.path)
    }
}

/// Organizar, común a la ventana y al panel de la barra. No lee ninguna carpeta hasta que se le pide, y nunca
/// ordena ni deshace dos cosas a la vez: cada una reescribe el historial y podría borrar la otra.
@MainActor @Observable final class OrganizerStore {
    static let shared = OrganizerStore(organizer: Organizer(home: FileManager.default.homeDirectoryForCurrentUser, historyURL: .applicationSupportDirectory.appending(path: "Brisa/organizador.json")))

    /// Un movimiento y, si se saltaría, el motivo.
    struct Planned: Equatable, Sendable {
        let move: OrganizerMove
        let problem: String?
    }

    /// Lo que enseña el panel. Vive aquí para sobrevivir a que se cierre a la mitad.
    struct Quick: Equatable, Sendable {
        enum Step: Equatable, Sendable {
            case reading, empty, working, undoing
            case unreadable(String, needsPermission: Bool)
            case review([Planned])
            /// Al menos uno se movió.
            case done(Organizer.Applied)
            /// Todo sigue donde estaba; con motivo, si se sabe.
            case notOrganized(String?)
            case undone(Organizer.Restored)
            case notUndone(String)
        }
        /// Distingue dos visitas a la misma carpeta: solo cuenta la última.
        fileprivate let id = UUID()
        let folder: KnownFolder
        fileprivate(set) var step = Step.reading
        /// Lo que se ordenó en esta visita, que es lo que se deshace.
        fileprivate var session: OrganizerSession.ID?
    }

    private(set) var history: [OrganizerSession] = []
    private(set) var isWorking = false
    /// Sube cada vez que se ordena o se deshace: las propuestas anteriores ya no valen.
    private(set) var revision = 0
    private(set) var quick: Quick?

    @ObservationIgnored private let organizer: Organizer
    @ObservationIgnored private var hasHistory = false

    init(organizer: Organizer) { self.organizer = organizer }

    // MARK: Común

    func loadHistory() async {
        guard !hasHistory else { return }
        let organizer = organizer, saved = await inBackground(.userInitiated) { organizer.history() }
        // Si mientras tanto se ordenó algo, lo leído ya es viejo.
        if !hasHistory { (history, hasHistory) = (saved, true) }
    }

    func plan(_ folder: URL, mode: Organizer.Mode) async -> Result<Organizer.Plan, Error> {
        let organizer = organizer
        return await inBackground(.userInitiated) { Result { try organizer.plan(folder, mode: mode) } }
    }

    func simulate(_ moves: [OrganizerMove]) async -> [Planned] {
        let organizer = organizer
        return await inBackground(.userInitiated) { moves.map { Planned(move: $0, problem: organizer.problem(with: $0)) } }
    }

    /// Nulo si ya había algo en marcha; entonces no hace nada.
    func apply(_ approved: [OrganizerMove], in folder: URL) async throws -> Organizer.Applied? {
        let organizer = organizer
        return try await alone { try organizer.apply(approved, in: folder) }
    }

    func undo(_ session: OrganizerSession) async throws -> Organizer.Restored? {
        let organizer = organizer
        return try await alone { try organizer.undo(session) }
    }

    private func alone<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T? {
        guard !isWorking else { return nil }
        isWorking = true
        let organizer = organizer
        // Sin cancelación: lo empezado se termina aunque se cierre la vista que lo pidió.
        let (result, saved) = await Task.detached { (Result { try work() }, organizer.history()) }.value
        (history, hasHistory, isWorking) = (saved, true, false)
        revision += 1
        return try result.get()
    }

    // MARK: Panel de la barra

    // Hay que llamarlas desde un `Task` y no desde `.task`, que se cancela al cerrar el panel.

    /// Lo que se puede deshacer aquí: lo de esta visita o, si no, lo último que se ordenó en esta carpeta.
    var undoable: OrganizerSession? {
        guard let quick else { return nil }
        if let id = quick.session { return history.first { $0.id == id } }
        return last(in: quick.folder.url)
    }
    /// Lo último que se ordenó en esa carpeta.
    func last(in folder: URL) -> OrganizerSession? { history.last { $0.folder.isSamePlace(as: folder) } }

    /// Lee la carpeta y simula el resultado, sin mover nada. Es lo que puede hacer que macOS pida permiso.
    func prepare(_ folder: KnownFolder) async {
        guard !isWorking else { return }
        let new = Quick(folder: folder)
        quick = new
        await loadHistory()
        let step: Quick.Step
        switch await plan(folder.url, mode: .files) {
        case .success(let plan): step = plan.moves.isEmpty ? .empty : .review(await simulate(plan.moves))
        case .failure(let error): step = .unreadable(error.localizedDescription, needsPermission: error.isPermissionDenied)
        }
        if quick?.id == new.id { quick?.step = step }
    }

    /// Mueve exactamente lo que se enseñó.
    func confirm() async {
        guard !isWorking, let quick, case .review(let planned) = quick.step else { return }
        let approved = planned.approved
        guard !approved.isEmpty else { return }
        self.quick?.step = .working
        do {
            guard let applied = try await apply(approved, in: quick.folder.url) else { return }
            self.quick?.session = applied.session?.id
            self.quick?.step = applied.moved > 0 ? .done(applied) : .notOrganized(nil)
        } catch { self.quick?.step = .notOrganized(error.localizedDescription) }
    }

    /// También repite lo que no pudo volver la primera vez.
    func undoQuick() async {
        guard !isWorking, let session = undoable else { return }
        quick?.session = session.id
        quick?.step = .undoing
        do {
            guard let restored = try await undo(session) else { return }
            quick?.step = .undone(restored)
        } catch { quick?.step = .notUndone(error.localizedDescription) }
    }

    /// Al cerrarse el panel. Pudo cerrarlo el aviso de permiso de macOS, así que lo que se está leyendo sigue; lo que
    /// ya se había visto no vuelve a salir.
    func panelClosed() {
        if quick?.step != .reading { reset() }
    }

    /// Vuelve a la página principal. Lo que esté en marcha se queda, para poder contar cómo acabó.
    func reset() {
        if quick?.step != .working && quick?.step != .undoing { quick = nil }
    }
}

extension [OrganizerStore.Planned] {
    var approved: [OrganizerMove] { filter { $0.problem == nil }.map(\.move) }
    var skipped: Self { filter { $0.problem != nil } }
}

/// Lo que irá a una misma carpeta.
struct OrganizerGroup: Identifiable, Equatable, Sendable {
    let name: String
    let moves: [OrganizerMove]
    var id: String { name }
    var hasRenames: Bool { moves.contains(where: \.isRenamed) }
}

extension [OrganizerMove] {
    /// De más a menos archivos.
    var byGroup: [OrganizerGroup] {
        Dictionary(grouping: self, by: \.group).map { OrganizerGroup(name: $0, moves: $1) }
            .sorted { ($1.moves.count, $0.name) < ($0.moves.count, $1.name) }
    }
}

extension URL {
    func isSamePlace(as other: URL) -> Bool { standardizedFileURL.path == other.standardizedFileURL.path }
}

extension Error {
    /// Lo negaron macOS o los permisos de la carpeta. A veces el motivo real viene dentro de otro error.
    var isPermissionDenied: Bool {
        let error = self as NSError
        switch (error.domain, error.code) {
        case (NSCocoaErrorDomain, NSFileReadNoPermissionError), (NSPOSIXErrorDomain, Int(EPERM)), (NSPOSIXErrorDomain, Int(EACCES)): return true
        default: return (error.userInfo[NSUnderlyingErrorKey] as? Error)?.isPermissionDenied ?? false
        }
    }
}
