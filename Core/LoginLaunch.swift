import Foundation

/// ¿La abrió macOS al iniciar sesión? Apple lo marca en el evento de apertura, pero no siempre: a veces la lanza
/// un agente intermedio sin la marca. Entonces cuenta haber arrancado con la sesión recién iniciada.
enum LoginLaunch {
    /// Con muchas apps al inicio, la última puede tardar un par de minutos.
    static let margin: TimeInterval = 180

    static func isSilent(isMarked: Bool, isLoginItem: @autoclosure () -> Bool, sessionStart: Date?, now: Date = .now) -> Bool {
        if isMarked { return true }
        guard let sessionStart, (0...margin).contains(now.timeIntervalSince(sessionStart)) else { return false }
        return isLoginItem()
    }

    /// Cuándo inició sesión este usuario en la pantalla del Mac.
    static func sessionStart(of user: String = NSUserName()) -> Date? {
        func text(_ field: some Any) -> String { withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) } }
        setutxent()
        defer { endutxent() }
        var start: Date?
        while let entry = getutxent()?.pointee {
            guard Int32(entry.ut_type) == USER_PROCESS, text(entry.ut_line) == "console", text(entry.ut_user) == user else { continue }
            start = Date(timeIntervalSince1970: TimeInterval(entry.ut_tv.tv_sec))
        }
        return start
    }
}
