import Foundation

enum Shell {
    static func run(_ executable: String, _ arguments: [String]) throws -> (status: Int32, output: Data) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, data)
    }

    /// Con texto de entrada, y contando también los errores. Pasado `limit`, se corta.
    static func run(_ executable: String, _ arguments: [String], input: Data, limit: TimeInterval = 180) throws -> (status: Int32, output: Data, errors: String) {
        let process = Process(), output = Pipe(), errors = Pipe(), stdin = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        (process.standardOutput, process.standardError, process.standardInput) = (output, errors, stdin)
        // Si acaba sin leerlo todo, que falle la escritura y no Brisa.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        let cut = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: cut)
        defer { cut.cancel() }
        // Todo a la vez: si no, con mucho texto se quedarían esperándose el uno al otro.
        nonisolated(unsafe) var data = Data(), problem = Data()
        let reading = DispatchGroup()
        DispatchQueue.global().async(group: reading) { data = output.fileHandleForReading.readDataToEndOfFile() }
        DispatchQueue.global().async(group: reading) { problem = errors.fileHandleForReading.readDataToEndOfFile() }
        try? stdin.fileHandleForWriting.write(contentsOf: input)
        try? stdin.fileHandleForWriting.close()
        reading.wait()
        process.waitUntilExit()
        return (process.terminationStatus, data, String(decoding: problem, as: UTF8.self))
    }
}
