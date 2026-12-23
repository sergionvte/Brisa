import IOKit.pwr_mgt
import XCTest

final class UtilitiesTests: XCTestCase {
    // MARK: Desplazamiento

    private func scroll(phase: Int64 = 0, momentum: Int64 = 0) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 3, wheel2: -2, wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
        return event
    }
    private let fields: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis1,
                                          .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2]

    /// ¿Invierte todos los ejes (`true`) o deja el evento intacto (`false`)?
    private func reverses(_ event: CGEvent, _ options: InputTap.Options) -> Bool? {
        let before = fields.map(event.getDoubleValueField)
        InputTap(options: options).handle(.scrollWheel, event)
        let after = fields.map(event.getDoubleValueField)
        return after == before.map { -$0 } ? true : after == before ? false : nil
    }

    func testMouseAndTrackpadAreReversedSeparately() throws {
        let mouse = InputTap.Options(reversesMouse: true), trackpad = InputTap.Options(reversesTrackpad: true)
        let both = InputTap.Options(reversesMouse: true, reversesTrackpad: true)
        XCTAssertEqual(reverses(try scroll(), mouse), true)
        XCTAssertEqual(reverses(try scroll(), trackpad), false)
        XCTAssertEqual(reverses(try scroll(), both), true)
        // Con los dedos puestos y durante la inercia, el mismo sentido.
        for (phase, momentum) in [(2, 0), (0, 2)] as [(Int64, Int64)] {
            XCTAssertEqual(reverses(try scroll(phase: phase, momentum: momentum), mouse), false)
            XCTAssertEqual(reverses(try scroll(phase: phase, momentum: momentum), trackpad), true)
            XCTAssertEqual(reverses(try scroll(phase: phase, momentum: momentum), both), true)
        }
    }

    // MARK: Clic central

    private let three = [CGPoint(x: 0.3, y: 0.5), CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.7, y: 0.5)]

    private func recognizes(_ steps: [([CGPoint], TimeInterval)]) -> Bool {
        var tap = ThreeFingerTap()
        return steps.map { tap.update($0.0, at: $0.1) }.last ?? false
    }

    func testThreeFingerTap() {
        let moved = three.map { CGPoint(x: $0.x + 0.1, y: $0.y) }
        XCTAssertTrue(recognizes([([three[0]], 0), (three, 0.02), ([three[1]], 0.12), ([], 0.14)]), "los dedos no bajan ni suben a la vez")
        XCTAssertFalse(recognizes([(three, 0), ([], 0.6)]), "demasiado largo")
        XCTAssertFalse(recognizes([(three, 0), (moved, 0.1), ([], 0.15)]), "es un deslizamiento")
        XCTAssertFalse(recognizes([(Array(three.prefix(2)), 0), ([], 0.1)]), "dos dedos")
        XCTAssertFalse(recognizes([(three, 0), (three + [.zero], 0.05), (three, 0.1), ([], 0.15)]), "cuatro dedos")
    }

    func testPressingWithThreeFingersBecomesAMiddleClickUntilRelease() throws {
        let input = InputTap(options: .init(threeFingers: true)), now = ProcessInfo.processInfo.systemUptime
        func send(_ type: CGEventType) throws -> CGEvent {
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left))
            input.handle(type, event)
            return event
        }
        XCTAssertFalse(input.touchesChanged(three, at: now))
        let down = try send(.leftMouseDown)
        XCTAssertEqual(down.type, .otherMouseDown)
        XCTAssertEqual(down.getIntegerValueField(.mouseEventButtonNumber), 2)
        XCTAssertFalse(input.touchesChanged([], at: now + 0.1), "no debe sumar otro clic")
        XCTAssertEqual(try send(.leftMouseDragged).type, .otherMouseDragged)
        XCTAssertEqual(try send(.leftMouseUp).type, .otherMouseUp)
        XCTAssertEqual(try send(.leftMouseDown).type, .leftMouseDown, "sin tres dedos, un clic normal")
        _ = input.touchesChanged(three, at: now - 5)
        XCTAssertEqual(try send(.leftMouseDown).type, .leftMouseDown, "un dato viejo del trackpad no afecta al ratón")
    }

    /// Envía los eventos como lo haría macOS y devuelve lo que vería la app.
    private func delivered(_ types: [CGEventType], by input: InputTap = InputTap(options: .init(buttonChord: true))) throws -> [CGEventType] {
        try types.flatMap { type in
            let button: CGMouseButton = [.rightMouseDown, .rightMouseUp, .rightMouseDragged].contains(type) ? .right : .left
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: button))
            let result = input.handle(type, event)
            return [result.first?.type, result.deliversCurrent ? event.type : nil].compactMap(\.self)
        }
    }

    func testBothButtonsTogetherAreOneMiddleClick() throws {
        let middle: [CGEventType] = [.otherMouseDown, .otherMouseUp]
        XCTAssertEqual(try delivered([.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp]), middle)
        XCTAssertEqual(try delivered([.rightMouseDown, .leftMouseDown, .leftMouseUp, .rightMouseUp]), middle)
        XCTAssertEqual(try delivered([.leftMouseDown, .leftMouseDragged, .rightMouseDown, .rightMouseDragged, .rightMouseUp, .leftMouseDragged, .leftMouseUp]),
                       [.mouseMoved, .otherMouseDown, .otherMouseDragged, .otherMouseUp, .mouseMoved], "un temblor no lo estropea ni arrastra nada")
    }

    func testNormalClicksArriveWholeAndInOrder() throws {
        let left: [CGEventType] = [.leftMouseDown, .leftMouseUp], right: [CGEventType] = [.rightMouseDown, .rightMouseUp]
        XCTAssertEqual(try delivered(left + left + right), left + left + right)
        let input = InputTap(options: .init(buttonChord: true))
        XCTAssertEqual(try delivered([.leftMouseDown, .rightMouseDown, .rightMouseUp, .leftMouseUp] + left, by: input), [.otherMouseDown, .otherMouseUp] + left,
                       "tras un clic central todo vuelve a la normalidad")
    }

    func testHoldingAButtonIsReleasedWhenTheWaitEnds() {
        var chord = ButtonChord()
        guard case .hold = chord.handle(.down(.left)) else { return XCTFail("debe retenerse") }
        XCTAssertTrue(chord.expire())
        XCTAssertFalse(chord.expire(), "solo se entrega una vez")
        guard case .pass = chord.handle(.dragged(.left)), case .pass = chord.handle(.up(.left)) else { return XCTFail("arrastrar debe funcionar") }
    }

    func testTrackpadClicksAreNeverHeldOrChanged() throws {
        let input = InputTap(options: .init(buttonChord: true))
        for type in [CGEventType.leftMouseDown, .rightMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseUp] {
            let button: CGMouseButton = [.rightMouseDown, .rightMouseUp].contains(type) ? .right : .left
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: button))
            event.setIntegerValueField(.mouseEventSubtype, value: 3)
            let result = input.handle(type, event)
            XCTAssertTrue(result.deliversCurrent)
            XCTAssertNil(result.first)
            XCTAssertEqual(event.type, type)
        }
    }

    func testAReplayedClickIsNotHeldAgain() throws {
        let input = InputTap(options: .init(buttonChord: true))
        let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left))
        event.setIntegerValueField(.eventSourceUserData, value: InputTap.replayed)
        XCTAssertTrue(input.handle(.leftMouseDown, event).deliversCurrent)
    }

    // MARK: Despierto

    private func assertions() -> [[String: Any]] {
        var all: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&all) == kIOReturnSuccess, let byProcess = all?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        return (byProcess[NSNumber(value: getpid())] ?? []).filter { ($0[kIOPMAssertionNameKey] as? String)?.hasPrefix("Brisa") == true }
    }

    func testAwakeAsksMacOSAndStops() throws {
        let screen = try XCTUnwrap(Awake(seconds: 60, allowsDisplaySleep: false))
        XCTAssertEqual(assertions().first?[kIOPMAssertionTypeKey] as? String, kIOPMAssertPreventUserIdleDisplaySleep)
        XCTAssertEqual(assertions().first?[kIOPMAssertionTimeoutKey] as? Double, 60)
        screen.stop()
        XCTAssertTrue(assertions().isEmpty)
        let system = try XCTUnwrap(Awake(seconds: nil, allowsDisplaySleep: true))
        XCTAssertEqual(assertions().first?[kIOPMAssertionTypeKey] as? String, kIOPMAssertPreventUserIdleSystemSleep)
        system.stop()
    }
}
