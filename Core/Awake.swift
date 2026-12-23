import Foundation
import IOKit.pwr_mgt

/// Pide a macOS que no duerma. Lo mantiene y lo retira el propio sistema, también al agotarse el tiempo o si Brisa se cierra.
struct Awake {
    private let id: IOPMAssertionID

    /// `seconds` nulo: hasta que se pare.
    init?(seconds: TimeInterval?, allowsDisplaySleep: Bool) {
        let type = allowsDisplaySleep ? kIOPMAssertPreventUserIdleSystemSleep : kIOPMAssertPreventUserIdleDisplaySleep
        var id = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithDescription(type as CFString, "Brisa: mantener despierto" as CFString, nil, nil, nil,
                                                        seconds ?? 0, seconds == nil ? nil : kIOPMAssertionTimeoutActionRelease as CFString, &id)
        guard result == kIOReturnSuccess else { return nil }
        self.id = id
    }

    func stop() { IOPMAssertionRelease(id) }
}
