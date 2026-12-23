import IOKit.pwr_mgt
import Synchronization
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

    private let center = CGPoint(x: 0.5, y: 0.5)

    private func recognizes(_ steps: [(Int, TimeInterval)], moving: Double = 0) -> Bool {
        var tap = ThreeFingerTap()
        return steps.enumerated().map { tap.update(fingers: $1.0, center: CGPoint(x: 0.5 + moving * Double($0), y: 0.5), at: $1.1) }.last ?? false
    }

    func testThreeFingerTap() {
        // Tomado de un toque real: los dedos no bajan ni suben a la vez.
        XCTAssertTrue(recognizes([(1, 0), (2, 0.016), (3, 0.032), (3, 0.08), (2, 0.12), (1, 0.136), (0, 0.16)]))
        XCTAssertFalse(recognizes([(3, 0), (0, 0.6)]), "demasiado largo")
        XCTAssertFalse(recognizes([(3, 0), (3, 0.1), (0, 0.15)], moving: 0.1), "es un deslizamiento")
        XCTAssertFalse(recognizes([(2, 0), (0, 0.1)]), "dos dedos")
        XCTAssertFalse(recognizes([(3, 0), (4, 0.05), (3, 0.1), (0, 0.15)]), "cuatro dedos")
    }

    func testPressingWithThreeFingersBecomesAMiddleClickUntilRelease() throws {
        let input = InputTap(options: .init(threeFingers: true))
        func send(_ type: CGEventType, trackpad: Bool = true) throws -> CGEvent {
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left))
            event.setIntegerValueField(.mouseEventSubtype, value: trackpad ? 3 : 0)
            input.handle(type, event)
            return event
        }
        XCTAssertFalse(input.touchesChanged(fingers: 3, center: center, at: 0))
        XCTAssertEqual(try send(.leftMouseDown, trackpad: false).type, .leftMouseDown, "el ratón no cambia aunque haya dedos en el trackpad")
        let down = try send(.leftMouseDown)
        XCTAssertEqual(down.type, .otherMouseDown)
        XCTAssertEqual(down.getIntegerValueField(.mouseEventButtonNumber), 2)
        XCTAssertFalse(input.touchesChanged(fingers: 0, center: .zero, at: 0.1), "no debe sumar otro clic")
        XCTAssertEqual(try send(.leftMouseDragged).type, .otherMouseDragged)
        XCTAssertEqual(try send(.leftMouseUp).type, .otherMouseUp)
        XCTAssertEqual(try send(.leftMouseDown).type, .leftMouseDown, "sin tres dedos, un clic normal")
    }

    /// Media hora de dedos en el trackpad. Antes, cada aviso alargaba la cadena de llamadas hasta cerrar la app.
    @MainActor func testTheTrackpadCanBeUsedForLong() {
        final class Counter: Sendable { let value = Mutex(0) }
        let counter = Counter(), trackpad = Trackpad(), frames = 200_000
        // Dos dedos y una posición imposible: así no se cuentan los avisos reales que lleguen mientras tanto.
        let mark = CGPoint(x: -1, y: -1)
        XCTAssertTrue(trackpad.start { _, center in if center == mark { counter.value.withLock { $0 += 1 } } })
        for _ in 0..<frames { Trackpad.deliver(fingers: 2, center: mark) }
        trackpad.stop()
        XCTAssertEqual(counter.value.withLock { $0 }, frames)
    }

    @MainActor func testTheTrackpadCanBeRead() {
        let trackpad = Trackpad()
        XCTAssertTrue(trackpad.start { _, _ in }, "macOS ha cambiado MultitouchSupport")
        trackpad.stop()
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

    // MARK: Gestos con el ratón

    func testAGestureWithoutMovingIsATap() {
        var gesture = MouseGesture()
        XCTAssertTrue(gesture.move(dx: 3, dy: -4, at: 0).isEmpty)
        guard case .tap = gesture.end(at: 0.1) else { return XCTFail("Debía ser un toque") }
    }

    func testAGestureFollowsTheHandAndKeepsItsDirection() {
        for (dx, dy, axis, sign) in [(20.0, 3.0, DockSwipe.Axis.horizontal, 1.0), (-20, 3, .horizontal, -1), (2, -20, .vertical, 1), (2, 20, .vertical, -1)] {
            var gesture = MouseGesture()
            XCTAssertEqual(gesture.move(dx: dx, dy: dy, at: 0).count, 2)
            XCTAssertEqual(gesture.axis, axis)
            let first = gesture.progress
            XCTAssertGreaterThan(first * sign, 0)
            _ = gesture.move(dx: dx, dy: dy, at: 0.01)
            XCTAssertEqual(gesture.progress, 2 * first, accuracy: 0.0001)
            // Un movimiento de lado ya no cambia de gesto.
            _ = gesture.move(dx: axis == .horizontal ? 0 : 300, dy: axis == .horizontal ? 300 : 0, at: 0.02)
            XCTAssertEqual(gesture.axis, axis)
            XCTAssertEqual(gesture.progress, 2 * first, accuracy: 0.0001)
            guard case .swipe(let events) = gesture.end(at: 0.03) else { return XCTFail("Debía ser un deslizamiento") }
            XCTAssertEqual(events.count, 2)
        }
    }

    func testAFastMouseSendsOneStepPerFrameWithoutLosingDistance() {
        var gesture = MouseGesture(), sent = 0
        for step in 0..<100 { sent += gesture.move(dx: 10, dy: 0, at: Double(step) * 0.001).count / 2 }
        XCTAssertLessThanOrEqual(sent, 14)
        XCTAssertEqual(gesture.progress, 1000 / MouseGesture.travel.horizontal, accuracy: 0.0001)
    }

    func testStoppingBeforeReleasingLeavesNoMomentum() {
        var gesture = MouseGesture()
        for step in 0..<5 { _ = gesture.move(dx: 30, dy: 0, at: Double(step) * 0.01) }
        XCTAssertGreaterThan(gesture.speed(at: 0.05), 1)
        XCTAssertEqual(gesture.speed(at: 0.5), 0)
    }

    func testTheSwipeRecordHasTheSizesMacOSExpects() {
        var swipe = DockSwipe(axis: .vertical)
        let events = swipe.advance(by: -0.5, phase: .began)
        XCTAssertEqual(events.map(\.type.rawValue), [30, 29])
        let moving = swipe.record(.changed, speed: 0, at: 1), ended = swipe.record(.ended, speed: 2, at: 1)
        XCTAssertEqual([moving.count, ended.count], [68, 96])
        func number(_ data: Data, _ offset: Int) -> Int32 { data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: Int32.self) } }
        XCTAssertEqual(number(moving, 64), -32768, "Medio recorrido hacia abajo")
        XCTAssertEqual(number(ended, 24), 2)
        XCTAssertEqual(number(ended, 88), 131072, "La velocidad va en el eje vertical")
    }

    func testWithGesturesTheButtonsNeverReachTheApps() throws {
        let input = InputTap(options: .init(buttonGestures: true))
        XCTAssertEqual(try delivered([.leftMouseDown, .rightMouseDown], by: input), [])
        XCTAssertNotNil(input.gesture)
        // Quieto: el puntero se mueve pero nadie ve un arrastre.
        XCTAssertEqual(try delivered([.leftMouseDragged], by: input), [.mouseMoved])
        XCTAssertNil(input.gesture?.axis)
    }

    /// Si un arrastre adelanta al clic, macOS mueve la ventana anterior.
    func testNothingOvertakesAClickThatWasHeld() throws {
        var posted: [CGEvent] = []
        let input = InputTap(options: .init(buttonGestures: true), post: { posted.append($0) })
        XCTAssertEqual(try delivered([.leftMouseDown], by: input), [])
        input.replayHeld()
        XCTAssertEqual(try delivered([.leftMouseDragged], by: input), [.leftMouseDown, .leftMouseDragged])
        let replay = try XCTUnwrap(posted.first)
        XCTAssertFalse(input.handle(.leftMouseDown, replay).deliversCurrent, "Ya se entregó")
        XCTAssertEqual(try delivered([.leftMouseDragged, .leftMouseUp], by: input), [.leftMouseDragged, .leftMouseUp])
        // Sin nada por medio, vale el que se volvió a enviar.
        XCTAssertEqual(try delivered([.leftMouseDown], by: input), [])
        input.replayHeld()
        XCTAssertTrue(input.handle(.leftMouseDown, posted[1]).deliversCurrent)
        XCTAssertEqual(try delivered([.leftMouseUp], by: input), [.leftMouseUp])
    }

    func testDraggingDoesNotWaitForTheOtherButton() throws {
        let input = InputTap(options: .init(buttonGestures: true), post: { _ in })
        XCTAssertEqual(try delivered([.leftMouseDown], by: input), [])
        let drag = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: .zero, mouseButton: .left))
        drag.setIntegerValueField(.mouseEventDeltaX, value: 6)
        let result = input.handle(.leftMouseDragged, drag)
        XCTAssertEqual(result.first?.type, .leftMouseDown)
        XCTAssertEqual(drag.type, .leftMouseDragged)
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
