import Darwin
import Foundation
import Observation

/// Un archivo del bolsillo. Se guarda una marca, no el archivo: si se mueve o cambia de nombre en el mismo disco, la marca lo encuentra.
struct ShelfItem: Codable, Equatable, Identifiable, Sendable {
    enum State: String, Codable, Sendable { case here, trashed, missing }
    var id = UUID()
    var bookmark: Data
    var path: String
    /// El número que le da el disco, que no cambia al moverlo ni se repite.
    var number: UInt64
    var state = State.here

    var url: URL { URL(filePath: path) }
    var name: String { FileManager.default.displayName(atPath: path) }

    init?(_ url: URL) {
        guard url.isFileURL, let mark = try? url.bookmarkData(), let info = Self.info(url.path) else { return nil }
        (bookmark, path, number) = (mark, url.standardizedFileURL.path, info.st_ino)
    }

    private static func info(_ path: String) -> stat? {
        var info = stat()
        return lstat(path, &info) == 0 ? info : nil
    }
    /// macOS prefiere lo que haya en el sitio de antes, aunque sea otro archivo. Si el nuestro sigue en ese disco, manda el nuestro.
    private static func path(of number: UInt64, on disk: dev_t) -> String? {
        let handle = open("/.vol/\(disk)/\(number)", O_EVTONLY | O_NOFOLLOW)
        guard handle >= 0 else { return nil }
        defer { close(handle) }
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(handle, F_GETPATH, &buffer) == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }
    /// La versión de antes, que algunas apps apartan un momento al guardar.
    private static func isLeftover(_ url: URL) -> Bool { url.pathComponents.contains { $0.hasPrefix(".DocumentRevisions") || $0 == "TemporaryItems" || $0.hasPrefix("(A Document Being Saved") } }
    private static func isTrashed(_ url: URL) -> Bool { url.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" } }

    /// Dónde está ahora. Nunca pide contraseñas ni conecta discos.
    func located() -> ShelfItem {
        var item = self, isStale = false
        guard let found = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &isStale),
              let info = Self.info(found.path) else {
            item.state = .missing
            return item
        }
        var place = found
        if info.st_ino != number {
            if let moved = Self.path(of: number, on: info.st_dev).map({ URL(filePath: $0) }), !Self.isTrashed(moved), !Self.isLeftover(moved) { place = moved } else {
                // Guardado de nuevo por su app: el de ahora es el bueno.
                item.number = info.st_ino
            }
            isStale = true
        }
        item.path = place.standardizedFileURL.path
        item.state = Self.isTrashed(place) ? .trashed : .here
        if isStale, let fresh = try? place.bookmarkData() { item.bookmark = fresh }
        return item
    }
}

/// Los archivos que se tienen a mano en el borde. Quitar uno del bolsillo nunca toca el archivo.
@MainActor @Observable final class ShelfStore {
    static let shared = ShelfStore(file: .applicationSupportDirectory.appending(path: "Brisa/estante.json"))

    private(set) var items: [ShelfItem] = []
    /// Lo que se ha ido quitando y dónde estaba, para deshacerlo paso a paso mientras la tarjeta siga abierta.
    private(set) var removed: [[(index: Int, item: ShelfItem)]] = []
    /// Cuántos de los últimos en llegar ya estaban; cambia `arrivals` con cada llegada.
    private(set) var repeated = 0
    private(set) var arrivals = 0
    @ObservationIgnored private let file: SavedFile
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var checking: Task<Void, Never>?

    init(file: URL) { self.file = SavedFile(file) }

    /// Solo lee la lista: los archivos no se miran hasta abrir el bolsillo.
    func load() {
        guard !isLoaded else { return }
        isLoaded = true
        items = file.read([ShelfItem].self) ?? []
    }
    private func save() { if isLoaded { try? file.write(items) } }

    /// Los que llegan van delante. Uno que ya estaba no se repite: pasa al principio.
    func add(_ urls: [URL]) async {
        let new = await inBackground(.userInitiated) { urls.compactMap(ShelfItem.init) }
        await locate()
        guard !new.isEmpty else { return }
        let old = Dictionary(items.map { ($0.path, $0) }) { first, _ in first }
        var paths: Set<String> = []
        let came = new.filter { paths.insert($0.path).inserted }.map { old[$0.path] ?? $0 }
        repeated = came.count { old[$0.path] != nil }
        items = came + items.filter { !paths.contains($0.path) }
        arrivals += 1
        save()
    }
    func remove(_ ids: Set<ShelfItem.ID>) {
        let gone = items.enumerated().filter { ids.contains($1.id) }
        guard !gone.isEmpty else { return }
        removed.append(gone.map { ($0, $1) })
        items.removeAll { ids.contains($0.id) }
        save()
    }
    func undo() {
        let paths = Set(items.map(\.path))
        guard let last = removed.popLast() else { return }
        for (index, item) in last where !paths.contains(item.path) { items.insert(item, at: min(index, items.count)) }
        save()
    }
    func forgetRemoved() { if !removed.isEmpty { removed = [] } }

    /// Vuelve a buscar cada archivo.
    func locate() async {
        let old = items
        guard !old.isEmpty else { return }
        let found = await inBackground(.userInitiated) { old.map { $0.located() } }
        // Entretanto se pudo quitar o añadir alguno.
        let fresh = Dictionary(found.map { ($0.id, $0) }) { first, _ in first }, now = items.map { fresh[$0.id] ?? $0 }
        guard now != items else { return }
        items = now
        save()
    }
    /// Tras soltarlos en otro sitio: Finder tarda en moverlos, y más si son grandes.
    func locateSoon() {
        checking?.cancel()
        checking = Task { [weak self] in
            for wait in [0.4, 1.6, 6] {
                guard (try? await Task.sleep(for: .seconds(wait))) != nil else { return }
                await self?.locate()
            }
        }
    }

    /// Los que se pueden arrastrar, buscados en este momento.
    func ready(_ ids: [ShelfItem.ID]) -> [ShelfItem] {
        items.filter { ids.contains($0.id) }.map { $0.located() }.filter { $0.state == .here }
    }
}

/// Lo elegido en el bolsillo, con las reglas de Finder.
struct ShelfSelection: Equatable {
    private(set) var ids: Set<ShelfItem.ID> = []
    /// Desde dónde cuenta ⇧.
    private var anchor: ShelfItem.ID?
    /// Hasta dónde han llegado las flechas.
    private var head: ShelfItem.ID?
    /// Lo que ya estaba elegido al empezar el recuadro.
    private var before: Set<ShelfItem.ID> = []

    /// Al pulsar. Uno que ya estaba elegido no cambia nada todavía: puede que se vayan a arrastrar todos.
    mutating func press(_ id: ShelfItem.ID, in order: [ShelfItem.ID], command: Bool, shift: Bool) {
        if shift, let from = anchor.flatMap(order.firstIndex), let to = order.firstIndex(of: id) {
            head = id
            return ids.formUnion(order[min(from, to)...max(from, to)])
        }
        if command { ids.formSymmetricDifference([id]) } else if !ids.contains(id) { ids = [id] }
        (anchor, head) = (id, id)
    }
    /// Con las flechas. Con ⇧ alarga desde el primero elegido. Devuelve a cuál ha llegado, para enseñarlo.
    mutating func step(_ step: Int, in order: [ShelfItem.ID], columns: Int, extends: Bool) -> ShelfItem.ID? {
        guard !order.isEmpty else { return nil }
        guard let from = (head ?? anchor).flatMap(order.firstIndex) ?? order.firstIndex(where: ids.contains), !ids.isEmpty else {
            let first = order[step > 0 ? 0 : order.count - 1]
            (ids, anchor, head) = ([first], first, first)
            return first
        }
        // Hacia abajo en una fila a medias, al último.
        let to = order.indices.contains(from + step) ? from + step : step == columns && from / columns < (order.count - 1) / columns ? order.count - 1 : from
        if extends, let start = anchor.flatMap(order.firstIndex) { ids = Set(order[min(start, to)...max(start, to)]) } else { (ids, anchor) = ([order[to]], order[to]) }
        head = order[to]
        return head
    }
    /// Al soltar sin haber arrastrado.
    mutating func release(_ id: ShelfItem.ID) { (ids, anchor, head) = ([id], id, id) }

    mutating func startSweep(adding: Bool) {
        if !adding { ids = [] }
        before = ids
    }
    /// Con ⌘ o ⇧, lo que toca el recuadro cambia respecto a lo que había.
    mutating func sweep(_ touched: Set<ShelfItem.ID>, command: Bool) { ids = command ? before.symmetricDifference(touched) : before.union(touched) }

    mutating func all(_ order: [ShelfItem.ID]) { ids = Set(order) }
    mutating func clear() { (ids, anchor, head) = ([], nil, nil) }

    /// Cuáles toca el recuadro en una cuadrícula: así cuentan también las que aún no se han dibujado.
    static func touched(by rect: CGRect, count: Int, columns: Int, cell: CGSize, gap: Double) -> [Int] {
        (0..<count).filter { index in
            CGRect(x: Double(index % columns) * (cell.width + gap), y: Double(index / columns) * (cell.height + gap), width: cell.width, height: cell.height).intersects(rect)
        }
    }
}
