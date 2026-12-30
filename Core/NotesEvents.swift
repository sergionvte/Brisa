import Foundation

/// Lo mismo que un guion de AppleScript, pedido a Notas directamente: sin lanzar `osascript`, que tarda medio segundo cada vez.
/// Nulo si algo no sale como se espera; entonces se recurre al guion.
enum NotesEvents {
    typealias Descriptor = NSAppleEventDescriptor

    static func note(_ id: String) -> Descriptor? { object("note", "ID  ", Descriptor(string: id), of: .null()) }
    static func folder(_ id: String) -> Descriptor? { object("cfol", "ID  ", Descriptor(string: id), of: .null()) }
    static func every(_ kind: String, of parent: Descriptor?) -> Descriptor? {
        var all = code("all ")
        return Descriptor(descriptorType: code("abso"), bytes: &all, length: MemoryLayout<UInt32>.size).flatMap { object(kind, "indx", $0, of: parent) }
    }

    static func get(_ property: String, of parent: Descriptor?) -> Descriptor? {
        guard let wanted = object("prop", "prop", Descriptor(typeCode: code(property)), of: parent) else { return nil }
        return try? send("core", "getd", [("----", wanted)])
    }
    /// Todas sus propiedades de una vez, para mirarlas por su código.
    static func all(of parent: Descriptor?) -> ((String) -> Descriptor?)? {
        guard let record = get("pALL", of: parent), record.isRecordDescriptor || record.numberOfItems > 0 else { return nil }
        return { record.forKeyword(code($0)) }
    }
    static func list(_ property: String, of parent: Descriptor?) -> [Descriptor]? {
        guard let answer = get(property, of: parent), answer.descriptorType == code("list") else { return nil }
        return (0..<answer.numberOfItems).compactMap { answer.atIndex($0 + 1) }
    }
    static func set(_ property: String, of parent: Descriptor?, to value: Descriptor) -> Bool {
        guard let wanted = object("prop", "prop", Descriptor(typeCode: code(property)), of: parent) else { return false }
        return (try? send("core", "setd", [("----", wanted), ("data", value)])) != nil
    }

    /// El identificador de la nota nueva. Si Notas tarda demasiado da error en vez de nulo: repetirlo podría crear dos.
    static func makeNote(in folder: String, body: String) throws -> String? {
        guard let place = self.folder(folder) else { return nil }
        let properties = Descriptor.record()
        properties.setDescriptor(Descriptor(string: body), forKeyword: code("body"))
        do {
            let made = try send("core", "crel", [("kocl", Descriptor(typeCode: code("note"))), ("insh", place), ("prdt", properties)])
            return made.flatMap(id)
        } catch where (error as NSError).code == -1712 { throw NotesApp.Failure.noAnswer } catch { return nil }
    }

    /// De una referencia como «note id "x"».
    static func id(_ reference: Descriptor) -> String? {
        reference.coerce(toDescriptorType: code("reco"))?.forKeyword(code("seld"))?.stringValue
    }

    private struct Refused: Error {}

    private static func send(_ suite: String, _ name: String, _ parameters: [(String, Descriptor)]) throws -> Descriptor? {
        let event = Descriptor.appleEvent(withEventClass: code(suite), eventID: code(name), targetDescriptor: Descriptor(bundleIdentifier: NotesApp.bundleID), returnID: -1, transactionID: 0)
        for (key, value) in parameters { event.setParam(value, forKeyword: code(key)) }
        let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 20)
        guard reply.paramDescriptor(forKeyword: code("errn"))?.int32Value ?? 0 == 0 else { throw Refused() }
        return reply.paramDescriptor(forKeyword: code("----")) ?? .null()
    }

    private static func object(_ kind: String, _ form: String, _ which: Descriptor, of parent: Descriptor?) -> Descriptor? {
        guard let parent else { return nil }
        let record = Descriptor.record()
        for (key, value) in [("want", Descriptor(typeCode: code(kind))), ("form", Descriptor(enumCode: code(form))), ("seld", which), ("from", parent)] {
            record.setDescriptor(value, forKeyword: code(key))
        }
        return record.coerce(toDescriptorType: code("obj "))
    }
    private static func code(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
