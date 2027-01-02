import AVFoundation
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

    /// Un ratón de mentira: `joined` dice si el otro botón llega a tiempo.
    private func input(_ options: InputTap.Options = .init(buttonChord: true), joined: Bool) -> InputTap {
        InputTap(options: options, joins: { _ in joined }, post: { _ in })
    }

    /// Envía los eventos como lo haría macOS y devuelve lo que vería la app.
    private func delivered(_ types: [CGEventType], by input: InputTap) throws -> [CGEventType] {
        try types.compactMap { type in
            let button: CGMouseButton = [.rightMouseDown, .rightMouseUp, .rightMouseDragged].contains(type) ? .right : .left
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: button))
            return input.handle(type, event) ? event.type : nil
        }
    }

    func testBothButtonsTogetherAreOneMiddleClick() throws {
        let middle: [CGEventType] = [.otherMouseDown, .otherMouseUp]
        let input = input(joined: true)
        XCTAssertEqual(try delivered([.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp], by: input), middle)
        XCTAssertEqual(try delivered([.rightMouseDown, .leftMouseDown, .leftMouseUp, .rightMouseUp], by: input), middle)
        XCTAssertEqual(try delivered([.leftMouseDown, .rightMouseDown, .rightMouseDragged, .rightMouseUp, .leftMouseDragged, .leftMouseUp], by: input),
                       [.otherMouseDown, .otherMouseDragged, .otherMouseUp, .mouseMoved], "al soltar uno ya no se arrastra nada")
    }

    /// Si a la app le llega una copia, macOS no la reconoce como clic y arrastra la ventana anterior.
    func testNormalClicksAndDragsPassUntouched() throws {
        let input = input(.init(buttonGestures: true), joined: false)
        for type in [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .rightMouseDragged, .rightMouseUp, .leftMouseDown, .leftMouseUp] {
            let button: CGMouseButton = [.rightMouseDown, .rightMouseUp, .rightMouseDragged].contains(type) ? .right : .left
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: 5, y: 7), mouseButton: button))
            event.setIntegerValueField(.mouseEventNumber, value: 42)
            let before = event.data as Data?
            XCTAssertTrue(input.handle(type, event))
            XCTAssertEqual(event.data as Data?, before)
        }
    }

    /// Un botón que la app ya recibió no puede formar un gesto: se quedaría sin saber que se soltó.
    func testAButtonTheAppAlreadyHasNeverStartsAGesture() {
        for first in [ButtonChord.Button.left, .right] {
            var chord = ButtonChord(), held = Set<ButtonChord.Button>()
            func down(_ button: ButtonChord.Button) -> ButtonChord.Action { held.insert(button); return chord.handle(.down(button)) { held.contains($0) } }
            func up(_ button: ButtonChord.Button) -> ButtonChord.Action { held.remove(button); return chord.handle(.up(button)) { _ in false } }
            let second = first.other
            XCTAssertEqual([down(first), down(second), up(first), down(first), up(first), up(second)], Array(repeating: .pass, count: 6))
            // Con los dos sueltos, el gesto vuelve a funcionar.
            XCTAssertEqual(chord.handle(.down(first)) { _ in true }, .middleDown)
        }
    }

    /// Si se pierde el aviso de que un botón se soltó, volver a pulsarlo lo arregla.
    func testALostReleaseDoesNotDisableTheGesture() {
        var chord = ButtonChord()
        XCTAssertEqual(chord.handle(.down(.right)) { _ in false }, .pass)
        XCTAssertEqual(chord.handle(.down(.right)) { _ in true }, .middleDown)
    }

    func testTheOtherButtonDuringADragIsANormalClick() {
        var chord = ButtonChord(), asked = 0
        for step in [ButtonChord.Input.down(.left), .dragged(.left), .down(.right), .up(.right), .dragged(.left), .up(.left)] {
            guard case .pass = chord.handle(step, joins: { _ in asked += 1; return false }) else { return XCTFail("debe pasar tal cual") }
        }
        XCTAssertEqual(asked, 1, "solo se espera al bajar el primero")
    }

    func testWaitingEndsAtOnceIfNothingIsPressed() throws {
        // Mira el ratón de verdad: si alguien lo está usando ahora mismo, no se puede comprobar.
        try XCTSkipIf(CGEventSource.buttonState(.hidSystemState, button: .right), "El botón derecho está pulsado")
        let start = ContinuousClock.now
        XCTAssertFalse(InputTap.waits(for: .right))
        XCTAssertLessThan(ContinuousClock.now - start, .milliseconds(200))
    }

    func testTrackpadClicksAreNeverChanged() throws {
        let input = input(joined: true)
        for type in [CGEventType.leftMouseDown, .rightMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseUp] {
            let button: CGMouseButton = [.rightMouseDown, .rightMouseUp].contains(type) ? .right : .left
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: button))
            event.setIntegerValueField(.mouseEventSubtype, value: 3)
            XCTAssertTrue(input.handle(type, event))
            XCTAssertEqual(event.type, type)
        }
    }

    // MARK: Vídeos en pausa

    private func click(at end: CGPoint, covered: Bool, fromTrackpad: Bool = false) throws -> CGPoint {
        let input = InputTap(options: .init(threeFingers: true, buttonGestures: true, pausedVideos: true), joins: { _ in false }, covers: { _ in covered })
        var last = CGPoint.zero
        for (type, point) in [(CGEventType.leftMouseDown, CGPoint(x: 100, y: 100)), (.leftMouseUp, end)] {
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left))
            if fromTrackpad { event.setIntegerValueField(.mouseEventSubtype, value: 3) }
            XCTAssertTrue(input.handle(type, event))
            XCTAssertEqual(event.type, type)
            last = event.location
        }
        return last
    }

    func testAClickOnAPausedVideoGoesThroughTheCover() throws {
        for fromTrackpad in [false, true] {
            XCTAssertEqual(try click(at: CGPoint(x: 101, y: 100), covered: true, fromTrackpad: fromTrackpad), CGPoint(x: 108, y: 100))
        }
        XCTAssertEqual(try click(at: CGPoint(x: 160, y: 130), covered: true), CGPoint(x: 160, y: 130), "seleccionar texto sigue igual")
        XCTAssertEqual(try click(at: CGPoint(x: 101, y: 100), covered: false), CGPoint(x: 101, y: 100), "los demás clics no cambian")
    }

    func testTheClickStaysOnScreen() {
        let screen = CGRect(x: 0, y: 0, width: 200, height: 200), edge = CGPoint(x: 199, y: 50)
        XCTAssertEqual(PausedVideo.release(pressed: edge, released: edge, screen: screen), CGPoint(x: 191, y: 50))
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
        for step in 0..<100 { sent += gesture.move(dx: 5, dy: 0, at: Double(step) * 0.001).count / 2 }
        XCTAssertLessThanOrEqual(sent, 14)
        XCTAssertEqual(gesture.progress, 500 / MouseGesture.travel.horizontal, accuracy: 0.0001)
    }

    func testMacOSMeasuresADesktopByHowManyThereAre() {
        XCTAssertEqual([0, 1, 2, 3, 5].map { Spaces.span(count: $0) }, [1, 1, 2, 1.5, 1.25])
    }

    func testAGestureCompletesOneDesktopAndNeverMore() {
        for desktop in [2, 1.5, 1.25] {
            for sign in [1.0, -1.0] {
                var gesture = MouseGesture(desktop: desktop)
                for step in 0..<20 { _ = gesture.move(dx: 200 * sign, dy: 0, at: Double(step) * 0.01) }
                XCTAssertEqual(gesture.progress, desktop * sign, accuracy: 0.0001, "Llega entero")
                XCTAssertEqual(gesture.speed(at: 0.2), 0, accuracy: 0.001, "Sin impulso hacia el siguiente")
                // Lo que se pasó no hay que deshacerlo: vuelve enseguida, y con impulso.
                _ = gesture.move(dx: -MouseGesture.travel.horizontal / 2 * sign, dy: 0, at: 0.21)
                XCTAssertEqual(gesture.progress, desktop / 2 * sign, accuracy: 0.0001)
                XCTAssertLessThan(gesture.speed(at: 0.22) * sign, -1)
            }
        }
    }

    func testAFlickKeepsEnoughMomentumToChangeDesktop() {
        var gesture = MouseGesture()
        for step in 0..<4 { _ = gesture.move(dx: 60, dy: 0, at: Double(step) * 0.01) }
        XCTAssertLessThan(gesture.progress, 0.5)
        XCTAssertGreaterThan(gesture.speed(at: 0.03), 5)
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
        let input = input(.init(buttonGestures: true), joined: true)
        XCTAssertEqual(try delivered([.leftMouseDown, .rightMouseDown], by: input), [])
        XCTAssertNotNil(input.gesture)
        // Quieto: el puntero se mueve pero nadie ve un arrastre.
        XCTAssertEqual(try delivered([.leftMouseDragged], by: input), [.mouseMoved])
        XCTAssertNil(input.gesture?.axis)
    }

    /// Los dos botones sin mover el ratón solo son un clic central si esa opción está marcada.
    func testWithoutMovingOnlyTheMiddleClickOptionDecides() throws {
        for (options, expected) in [(InputTap.Options(buttonGestures: true), 0), (.init(threeFingers: true, buttonGestures: true), 0),
                                    (.init(buttonChord: true, buttonGestures: true), 1)] {
            var clicks = 0
            let input = InputTap(options: options, joins: { _ in true }, post: { _ in }, click: { clicks += 1 })
            XCTAssertEqual(try delivered([.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp], by: input), [])
            XCTAssertEqual(clicks, expected)
        }
    }

    // MARK: Arranque

    func testOnlyALaunchWithTheSessionIsSilent() {
        let now = Date.now
        func isSilent(_ marked: Bool, _ item: Bool, _ seconds: Double?) -> Bool {
            LoginLaunch.isSilent(isMarked: marked, isLoginItem: item, sessionStart: seconds.map { now.addingTimeInterval(-$0) }, now: now)
        }
        XCTAssertTrue(isSilent(true, true, 5000), "con la marca de Apple")
        XCTAssertTrue(isSilent(false, true, 2), "sin marca, recién iniciada la sesión")
        XCTAssertFalse(isSilent(false, true, 600), "abierta a mano más tarde")
        XCTAssertFalse(isSilent(false, false, 2), "no arranca con el Mac: la abrió la persona")
        XCTAssertFalse(isSilent(false, true, nil))
    }

    func testTheSessionStartIsKnown() throws {
        XCTAssertLessThanOrEqual(try XCTUnwrap(LoginLaunch.sessionStart()), .now)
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

    /// Encender y apagar una utilidad muchas veces no puede dejar hilos sueltos. Necesita el permiso de Accesibilidad.
    func testTurningOffEndsTheThread() throws {
        // El hilo retiene su `InputTap` hasta que termina. Contar hilos por su nombre no sirve: macOS a veces lo deja ilegible.
        struct Weak { weak var tap: InputTap? }
        var started: [Weak] = []
        for _ in 1...100 {
            try autoreleasepool {
                let tap = InputTap(options: .init(reversesTrackpad: true))
                guard tap.start() else { throw XCTSkip("Sin permiso de Accesibilidad") }
                started.append(Weak(tap: tap))
                tap.stop(waits: true)
            }
        }
        for _ in 0..<500 where started.contains(where: { $0.tap != nil }) { usleep(1000) }
        XCTAssertEqual(started.count { $0.tap != nil }, 0)
    }

    // MARK: Bordes del trackpad

    /// Recorre los puntos con un dedo, lo levanta y suma los pasos de cada borde.
    private func slide(_ points: [(Double, Double)], free: Bool = true) -> (left: Int, right: Int, ends: Int) {
        var slide = EdgeSlide(), result = (left: 0, right: 0, ends: 0)
        for touches in points.map({ [EdgeSlide.Touch(id: 1, x: $0.0, y: $0.1)] }) + [[]] {
            switch slide.update(touches, canStart: { free }) {
            case .slide(.left, let steps): result.left += steps
            case .slide(.right, let steps): result.right += steps
            case .end: result.ends += 1
            case .none, .slide: break
            }
        }
        return result
    }
    private func vertical(x: Double, from: Double, to: Double) -> [(Double, Double)] { (0...60).map { (x, from + (to - from) * Double($0) / 60) } }

    func testSlidingAlongAnEdgeCoversTheWholeRange() {
        let up = slide(vertical(x: 0.99, from: 0.04, to: 0.96)), down = slide(vertical(x: 0.01, from: 0.96, to: 0.04))
        XCTAssertTrue(16...19 ~= up.right, "\(up)")
        XCTAssertEqual(down.left, -up.right)
        XCTAssertEqual([up.left, down.right, up.ends, down.ends], [0, 0, 1, 1])
    }

    func testEverydayUseNeverCounts() {
        let cases: [(String, [(Double, Double)])] = [
            ("dentro", vertical(x: 0.95, from: 0.1, to: 0.9)), ("roce", vertical(x: 0.99, from: 0.5, to: 0.55)), ("quieto", vertical(x: 0.01, from: 0.5, to: 0.5)),
            ("de lado", (0...40).map { (0.99 - Double($0) / 80, 0.5) }), ("en diagonal", (0...40).map { (0.01 + Double($0) / 80, 0.3 + Double($0) / 80) }),
            ("llega al borde", [(0.9, 0.2), (0.95, 0.25)] + vertical(x: 0.99, from: 0.3, to: 0.9)),
        ]
        for (name, points) in cases { XCTAssertTrue(slide(points) == (0, 0, 0), name) }
        XCTAssertTrue(slide(vertical(x: 0.99, from: 0.1, to: 0.9), free: false) == (0, 0, 0), "escribiendo")
    }

    func testTopAndBottomEdgesSlideSideways() {
        func slide(_ points: [(Double, Double)]) -> [EdgeSlide.Edge: Int] {
            var slide = EdgeSlide(edges: [.top, .bottom]), result: [EdgeSlide.Edge: Int] = [:]
            for point in points {
                if case .slide(let edge, let steps) = slide.update([.init(id: 1, x: point.0, y: point.1)], canStart: { true }) { result[edge, default: 0] += steps }
            }
            return result
        }
        func sideways(y: Double, from: Double, to: Double) -> [(Double, Double)] { vertical(x: y, from: from, to: to).map { ($0.1, $0.0) } }
        let up = slide(sideways(y: 0.98, from: 0.04, to: 0.96)), down = slide(sideways(y: 0.02, from: 0.96, to: 0.04))
        XCTAssertTrue(16...19 ~= up[.top] ?? 0, "\(up)")
        XCTAssertEqual(down, [.bottom: -(up[.top] ?? 0)])
        let cases: [(String, [(Double, Double)])] = [
            ("dentro", sideways(y: 0.9, from: 0.1, to: 0.9)), ("roce", sideways(y: 0.98, from: 0.5, to: 0.53)), ("lateral", vertical(x: 0.99, from: 0.2, to: 0.8)),
            ("hacia dentro", vertical(x: 0.5, from: 0.98, to: 0.3)), ("en diagonal", (0...40).map { (0.3 + Double($0) / 80, 0.02 + Double($0) / 60) }),
        ]
        for (name, points) in cases { XCTAssertEqual(slide(points), [:], name) }
    }

    func testTopEdgeIsVolumeAndBottomIsBrightness() {
        let keys = Mutex<[EdgeControl.Key]>([])
        let control = EdgeControl(.topAndBottom, canStart: { true }, press: { key in keys.withLock { $0.append(key) } }, hold: { _ in })
        for (y, xs) in [(0.99, [0.2, 0.3]), (0.99, [0.3, 0.2]), (0.01, [0.2, 0.3]), (0.01, [0.3, 0.2])] {
            for x in xs { control.touchesChanged([.init(id: 1, x: x, y: y)]) }
            control.touchesChanged([])
        }
        XCTAssertEqual(keys.withLock { $0 }, [.soundUp, .soundDown, .brightnessUp, .brightnessDown])
    }

    func testVibratesOncePerStepAndOnlyWhileSliding() {
        let keys = Mutex(0), ticks = Mutex(0)
        let control = EdgeControl(canStart: { true }, press: { _ in keys.withLock { $0 += 1 } }, hold: { _ in }, vibrate: { if $0 == .step { ticks.withLock { $0 += 1 } } })
        func send(x: Double, _ ys: [Double]) -> [Int] {
            keys.withLock { $0 = 0 }
            ticks.withLock { $0 = 0 }
            for y in ys { control.touchesChanged([.init(id: 1, x: x, y: y)]) }
            control.touchesChanged([])
            return [keys.withLock { $0 }, ticks.withLock { $0 }]
        }
        XCTAssertEqual(send(x: 0.99, [0.2, 0.22]), [0, 0], "Un roce no vibra")
        XCTAssertEqual(send(x: 0.5, [0.2, 0.6]), [0, 0], "Fuera del borde no vibra")
        XCTAssertEqual(send(x: 0.99, [0.2, 0.3, 0.31, 0.36]), [2, 2], "Una vez por paso, no por movimiento")
        XCTAssertEqual(send(x: 0.99, [0.2, 0.3, 0.52]), [5, 2], "Varios pasos de golpe vibran una vez")
    }

    /// La conexión con el trackpad se abre con el primer paso: si no llega el final, se queda abierta.
    func testEverySlideThatVibratesEnds() {
        let seen = Mutex<[EdgeControl.Vibration]>([])
        let control = EdgeControl(.topAndBottom, canStart: { true }, press: { _ in }, hold: { _ in }, vibrate: { event in seen.withLock { $0.append(event) } })
        func touch(_ points: (Double, Double)...) { control.touchesChanged(points.enumerated().map { .init(id: Int32($0.offset), x: $0.element.0, y: $0.element.1) }) }
        touch((0.2, 0.01)); touch((0.3, 0.01)); touch()
        touch((0.2, 0.01)); touch((0.3, 0.01)); touch((0.3, 0.5)); touch()
        touch((0.2, 0.01)); touch((0.3, 0.01)); touch((0.3, 0.01), (0.6, 0.5)); touch()
        XCTAssertEqual(seen.withLock { $0 }, [.step, .end, .step, .end, .step, .end], "levantar, apartarse y otro dedo")
    }

    /// Un dedo parado siempre tiembla un poco: como mucho termina el paso que estaba a punto de dar.
    func testAStillFingerDoesNotKeepVibrating() {
        let ticks = Mutex(0)
        for stop in stride(from: 0.3, through: 0.6, by: 0.0025) {
            let control = EdgeControl(canStart: { true }, press: { _ in }, hold: { _ in }, vibrate: { if $0 == .step { ticks.withLock { $0 += 1 } } })
            func move(to y: Double) { control.touchesChanged([.init(id: 1, x: 0.99, y: y)]) }
            for y in stride(from: 0.2, through: stop, by: 0.005) { move(to: y) }
            ticks.withLock { $0 = 0 }
            for index in 0..<200 { move(to: stop + (index % 2 == 0 ? 0.02 : -0.02)) }
            XCTAssertLessThanOrEqual(ticks.withLock { $0 }, 1, "Parado en \(stop)")
        }
    }

    func testASecondFingerStopsTheSlideUntilAllLift() {
        var slide = EdgeSlide()
        func update(_ touches: (Int32, Double)...) -> EdgeSlide.Output { slide.update(touches.map { .init(id: $0.0, x: 0.99, y: $0.1) }) { true } }
        XCTAssertEqual(update((1, 0.2)), .none)
        XCTAssertEqual(update((1, 0.3)), .slide(.right, steps: 1))
        XCTAssertEqual(update((1, 0.3), (2, 0.5)), .end)
        XCTAssertEqual(update((1, 0.6)), .none)
        XCTAssertEqual(slide.update([]) { true }, .none)
        XCTAssertEqual(update((3, 0.6)), .none)
        XCTAssertEqual(update((3, 0.5)), .slide(.right, steps: -1))
    }

    /// Con la memoria tal como llega de macOS: un dedo que solo flota no cuenta, y el puntero se sujeta y se suelta.
    func testEdgesPressTheRightKeys() {
        let keys = Mutex<[EdgeControl.Key]>([]), holds = Mutex<[Bool]>([])
        let control = EdgeControl(canStart: { true }, press: { key in keys.withLock { $0.append(key) } }, hold: { point in holds.withLock { $0.append(point != nil) } })
        func send(x: Float, _ ys: [Float], state: Int32 = 4) {
            for y in ys {
                var frame = [UInt8](repeating: 0, count: 96)
                frame.withUnsafeMutableBytes {
                    $0.storeBytes(of: 7, toByteOffset: 16, as: Int32.self)
                    $0.storeBytes(of: state, toByteOffset: 20, as: Int32.self)
                    $0.storeBytes(of: x, toByteOffset: 32, as: Float.self)
                    $0.storeBytes(of: y, toByteOffset: 36, as: Float.self)
                }
                control.touchesChanged(frame.withUnsafeBytes { Trackpad.touches(in: $0.baseAddress!, count: 1) })
            }
            control.touchesChanged([])
        }
        send(x: 0.99, [0.2, 0.9], state: 2)
        XCTAssertTrue(keys.withLock { $0 }.isEmpty)
        send(x: 0.99, [0.2, 0.3])
        send(x: 0.99, [0.3, 0.2])
        send(x: 0.01, [0.2, 0.3])
        send(x: 0.01, [0.3, 0.2])
        XCTAssertEqual(keys.withLock { $0 }, [.soundUp, .soundDown, .brightnessUp, .brightnessDown])
        XCTAssertEqual(holds.withLock { $0 }, [true, false, true, false, true, false, true, false])
    }

    // MARK: Acciones de los bordes y las esquinas

    func testEachEdgeDoesWhatWasChosen() {
        let seen = Mutex<[EdgeControl.Command]>([]), keys = Mutex<[EdgeControl.Key]>([])
        func run(_ actions: EdgeActions, _ points: (Double, Double)...) -> ([EdgeControl.Command], [EdgeControl.Key]) {
            seen.withLock { $0 = [] }
            keys.withLock { $0 = [] }
            let control = EdgeControl(actions, canStart: { true }, press: { key in keys.withLock { $0.append(key) } }, perform: { command in seen.withLock { $0.append(command) } }, hold: { _ in })
            for point in points { control.touchesChanged([.init(id: 1, x: point.0, y: point.1)]) }
            control.touchesChanged([])
            return (seen.withLock { $0 }, keys.withLock { $0 })
        }
        let long = [(0.2, 0.99), (0.3, 0.99), (0.41, 0.99), (0.3, 0.99)]
        func top(_ action: EdgeActions.Slide) -> ([EdgeControl.Command], [EdgeControl.Key]) { run(.init(edges: [.top: action]), long[0], long[1], long[2], long[3]) }
        XCTAssertEqual(top(.seek).0, [.seek(1), .seek(2), .seek(-2)])
        XCTAssertEqual(top(.windows).0, [.windows(1), .windows(2), .windows(-2), .windowsEnd])
        XCTAssertEqual(top(.timer).0, [.timer(1), .timer(2), .timer(-2), .pickEnd(isLifted: true)])
        XCTAssertEqual(top(.clips).0, [.clips(1), .clips(3), .clips(-3), .pickEnd(isLifted: true)])
        XCTAssertEqual(run(.init(edges: [.top: .clips]), (0.2, 0.99), (0.3, 0.99), (0.3, 0.7)).0, [.clips(1), .pickEnd(isLifted: false)], "Apartarse del borde es arrepentirse")
        XCTAssertEqual(top(.desktop).0, [.desktop(1)], "Una vez por gesto")
        XCTAssertEqual(top(.track).1, [.next], "Una vez por gesto")
        XCTAssertEqual(run(.init(edges: [.left: .track]), (0.01, 0.6), (0.01, 0.4)).1, [.previous])
        XCTAssertTrue(run(.init(edges: [.left: .volume]), (0.99, 0.2), (0.99, 0.6)).1.isEmpty, "Un borde apagado no hace nada")
    }

    /// Las acciones que avanzan con el dedo, y las teclas y el desplazamiento que mandan.
    func testNewSlidesFollowTheFinger() {
        func run(_ action: EdgeActions.Slide, on edge: EdgeSlide.Edge = .top, speed: EdgeActions.Speed = .normal, isNatural: Bool = false, _ path: [Double]) -> [EdgeControl.Command] {
            let seen = Mutex<[EdgeControl.Command]>([])
            let control = EdgeControl(.init(edges: [edge: action], speed: speed), canStart: { true }, press: { _ in }, perform: { command in seen.withLock { $0.append(command) } }, hold: { _ in }, isNatural: { isNatural })
            for at in path { control.touchesChanged([edge == .top ? .init(id: 1, x: at, y: 0.99) : .init(id: 1, x: 0.99, y: at)]) }
            control.touchesChanged([])
            return seen.withLock { $0 }
        }
        XCTAssertEqual(run(.tabs, [0.2, 0.3, 0.35, 0.39, 0.3]), [.tabs(1), .tabs(1), .tabs(-1)])
        XCTAssertEqual(run(.undo, [0.5, 0.4]), [.undo(-1)])
        XCTAssertEqual(run(.cursor, [0.5, 0.6, 0.64]), [.cursor(1, byLines: false), .cursor(1, byLines: false)])
        XCTAssertEqual(run(.cursor, on: .right, [0.5, 0.4]), [.cursor(-1, byLines: true)])
        // Un desplazamiento lento no pierde nada por el camino. Los laterales siguen el sentido del trackpad; arriba, la derecha siempre avanza.
        func points(_ commands: [EdgeControl.Command]) -> Int { commands.reduce(0) { if case .scroll(let points) = $1 { $0 + points } else { $0 } } }
        let path = (0...3000).map { 0.2 + Double($0) / 5000 }
        XCTAssertEqual(points(run(.scroll, on: .right, path)), 1800, accuracy: 1)
        XCTAssertEqual(points(run(.scroll, on: .right, isNatural: true, path)), -1800, accuracy: 1)
        XCTAssertEqual(points(run(.scroll, path)), -1800, accuracy: 1)
        XCTAssertEqual(points(run(.scroll, isNatural: true, path)), -1800, accuracy: 1)
        XCTAssertEqual(points(run(.scroll, speed: .fast, path)), -2880, accuracy: 1)
        XCTAssertTrue(run(.scroll, on: .right, [0.2, 0.22]).isEmpty, "Un roce no desplaza")
    }

    /// Hacia donde se empieza es avanzar; volver del todo es no elegir.
    func testPickingWorksFromEitherEndAndCanBeUndone() {
        for way in [1, -1] {
            var pick = EdgePick(count: 5)
            XCTAssertEqual(pick.way, 0)
            pick.move(way)
            XCTAssertEqual(pick.chosen, 0, "El primer paso enseña lo primero")
            pick.move(3 * way)
            XCTAssertEqual(pick.chosen, 3)
            pick.move(9 * way)
            XCTAssertEqual(pick.chosen, 4, "No se sale por el final")
            pick.move(-way)
            XCTAssertEqual(pick.chosen, 3, "Al volver responde enseguida")
            pick.move(-9 * way)
            XCTAssertNil(pick.chosen)
            pick.move(way)
            XCTAssertEqual(pick.chosen, 0)
        }
        var none = EdgePick(count: 0)
        none.move(4)
        XCTAssertNil(none.chosen)
    }

    /// Con ⌥, segundos a partir de los minutos que ya había; al soltarla, lo afinado se queda.
    func testOptionTunesTheSecondsOfTheChosenMinutes() {
        for way in [1, -1] {
            var time = TimerPick()
            time.move(way, isFine: false)
            time.move(6 * way, isFine: false)
            XCTAssertEqual(time.seconds, 480)
            // Pulsarla y soltarla sin moverse no cambia nada.
            time.refine(true)
            XCTAssertEqual(time.fine, 480)
            time.refine(false)
            XCTAssertNil(time.fine)
            XCTAssertEqual(time.seconds, 480)
            time.move(5 * way, isFine: true)
            XCTAssertEqual(time.seconds, 505)
            time.refine(false)
            XCTAssertEqual(time.seconds, 505, "Soltar ⌥ antes de levantar el dedo no pierde los segundos")
            var back = time
            time.move(way, isFine: false)
            XCTAssertEqual(time.seconds, 600)
            back.move(-way, isFine: false)
            XCTAssertEqual(back.seconds, 480)
            back.move(-way, isFine: true)
            XCTAssertEqual(back.seconds, 475, "También hacia atrás")
            back.move(-999 * way, isFine: true)
            XCTAssertNil(back.seconds, "Atrás del todo es no poner ninguno, como con los minutos")
            back.move(way, isFine: true)
            XCTAssertEqual(back.seconds, TimerPick.step, "Y desde ahí se sigue de 5 en 5, sin saltar a un minuto")
            var minute = back
            minute.move(way, isFine: false)
            XCTAssertEqual(minute.seconds, 60)
            back.move(-way, isFine: false)
            XCTAssertNil(back.seconds)
            back.refine(true)
            XCTAssertEqual(back.fine, 0)
            XCTAssertNil(back.seconds)
            back.refine(false)
            XCTAssertNil(back.fine)
            XCTAssertNil(back.seconds)
            back.move(9999 * way, isFine: true)
            XCTAssertEqual(back.seconds, 5400)
            back.move(way, isFine: false)
            XCTAssertEqual(back.seconds, 5400)
        }
        // Empezando con ⌥, cuenta desde cero: así se llega a menos de un minuto sin tener que retroceder.
        for way in [1, -1] {
            var held = TimerPick()
            held.refine(true)
            XCTAssertNil(held.fine, "Sin moverse no hay nada que afinar")
            var seen: [Int?] = []
            for _ in 0..<13 { held.move(way, isFine: true); seen.append(held.seconds) }
            XCTAssertEqual(seen, (1...13).map { $0 * 5 })
            held.move(-7 * way, isFine: true)
            XCTAssertEqual(held.seconds, 30)
            held.refine(false)
            XCTAssertEqual(held.seconds, 30, "Soltar ⌥ antes de levantar el dedo no lo cambia")
            held.move(way, isFine: false)
            XCTAssertEqual(held.seconds, 60)
            var quick = TimerPick()
            quick.move(3 * way, isFine: true)
            XCTAssertEqual(quick.seconds, 15)
        }
    }

    @MainActor func testEveryTimerSoundHasItsOwnNameAndAlwaysSoundsSomething() {
        XCTAssertEqual(Set(TimerSound.allCases.map(\.name)).count, TimerSound.allCases.count)
        for sound in TimerSound.allCases {
            guard let url = sound.url else { XCTAssertEqual(sound, .none); continue }
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), sound.rawValue)
        }
    }

    /// La alarma se oye por encima de la música, que suele ir a unos −14 dB, y no se rompe.
    func testAlarmTonesAreRaisedWithoutClipping() throws {
        for sound in TimerSound.allCases {
            guard let url = sound.url else { continue }
            let player = try AVAudioPlayer(data: XCTUnwrap(Loudness.wave(of: url)))
            XCTAssertGreaterThan(player.duration, 1, sound.rawValue)
            let file = try AVAudioFile(forReading: url), buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
            try file.read(into: buffer)
            let rate = buffer.format.sampleRate, channels = (0..<Int(buffer.format.channelCount)).map { Array(UnsafeBufferPointer(start: buffer.floatChannelData![$0], count: Int(buffer.frameLength))) }
            let loud = Loudness.raise(channels, rate: rate), before = Loudness.level(channels, rate: rate), after = Loudness.level(loud, rate: rate)
            print("TONO", sound.rawValue, before, after)
            XCTAssertGreaterThan(after, -12, sound.rawValue)
            XCTAssertLessThanOrEqual(loud.flatMap { $0 }.lazy.map(abs).max()!, Loudness.ceiling + 0.001)
        }
        XCTAssertEqual(Loudness.raise([[0, 0, 0]], rate: 44100), [[0, 0, 0]])
        XCTAssertEqual(Loudness.raise([], rate: 44100), [])
    }

    /// Solo reanuda lo que se paró por la alarma.
    @MainActor func testAlarmOnlyResumesWhatItPaused() async {
        for (isPlaying, stops, expected) in [(true, true, [false, true]), (true, false, [false]), (false, false, [])] {
            var now: Set<pid_t> = isPlaying ? [1, 2] : [], sent: [Bool] = []
            let others = OtherAudio(pause: .milliseconds(1), tries: 5, playing: { now }) { sent.append($0); if !$0, stops { now = [2] } }
            await others.resume()?.value
            XCTAssertEqual(sent, expected)
        }
    }

    /// El dedo rueda al levantarse: ese último paso no cuenta si antes estaba quieto.
    func testStepWhileLiftingIsTakenBack() {
        func commands(_ moves: [(Double, Double)], liftAt: Double) -> [EdgeControl.Command] {
            let done = Mutex<[EdgeControl.Command]>([])
            let control = EdgeControl(.init(edges: [.left: .timer]), canStart: { true }, press: { _ in }, perform: { command in done.withLock { $0.append(command) } }, hold: { _ in }, pointer: { .zero })
            for (time, y) in moves { control.touchesChanged([.init(id: 1, x: 0.01, y: y)], at: time) }
            control.touchesChanged([], at: liftAt)
            return done.withLock { $0.filter { if case .timer = $0 { false } else { true } } }
        }
        let start = [(0.0, 0.2), (0.1, 0.28), (0.2, 0.34)]
        XCTAssertEqual(commands(start + [(0.7, 0.40)], liftAt: 0.75), [.slipped, .pickEnd(isLifted: true)])
        XCTAssertEqual(commands(start + [(0.7, 0.40)], liftAt: 0.9), [.pickEnd(isLifted: true)], "Se ha visto: cuenta")
        XCTAssertEqual(commands(start + [(0.25, 0.40)], liftAt: 0.28), [.pickEnd(isLifted: true)], "Deslizando rápido, también")
        XCTAssertEqual(commands([(0, 0.2), (0.5, 0.28)], liftAt: 0.52), [.pickEnd(isLifted: true)], "El primer paso cuenta siempre")
    }

    /// Con uno en marcha, lo primero es quitarlo.
    func testRunningTimerIsRemovedFirst() {
        for way in [1, -1] {
            var time = TimerPick(replaces: true)
            time.move(way, isFine: false)
            XCTAssertNil(time.seconds)
            time.move(way, isFine: false)
            XCTAssertEqual(time.seconds, 60)
            var fine = TimerPick(replaces: true)
            fine.move(way, isFine: true)
            XCTAssertNil(fine.seconds)
            fine.move(way, isFine: true)
            XCTAssertEqual(fine.seconds, 5)
        }
    }

    @MainActor func testCountdownCountsMinutesAndEndsOnce() async throws {
        let now = Date.now
        XCTAssertEqual([0.0, 1, 60, 61, 480].map { Countdown.minutes(until: now + $0, from: now) }, [0, 1, 1, 2, 8])
        XCTAssertEqual(Countdown.choices, Countdown.choices.sorted())
        XCTAssertTrue(Countdown.text(90, locale: Locale(identifier: "es_ES")).contains("30"))
        XCTAssertEqual([5, 505, 3600, 5395].map(Countdown.clock), ["0:05", "8:25", "1:00:00", "1:29:55"])
        let countdown = Countdown()
        var ended: [Int] = []
        countdown.finished = { ended.append($0) }
        countdown.start(seconds: 45, in: 0.2)
        XCTAssertEqual(countdown.minutesLeft, 1)
        // Uno nuevo sustituye al anterior, y quitado no suena.
        countdown.start(seconds: 505, in: 0.3)
        try await Task.sleep(for: .seconds(0.8))
        XCTAssertEqual(ended, [505])
        XCTAssertNil(countdown.end)
        countdown.start(seconds: 180, in: 0.2)
        countdown.stop()
        try await Task.sleep(for: .seconds(0.5))
        XCTAssertEqual(ended, [505])
    }

    func testSpeedChangesTheStepAndOptionMakesItFine() {
        let keys = Mutex((whole: 0, fine: 0))
        func run(_ action: EdgeActions.Slide, _ speed: EdgeActions.Speed, isFine: Bool = false) -> [Int] {
            keys.withLock { $0 = (0, 0) }
            let control = EdgeControl(.init(edges: [.right: action], speed: speed), canStart: { true }, press: { _ in keys.withLock { $0.whole += 1 } },
                                      pressFine: { _ in keys.withLock { $0.fine += 1 } }, isFine: { isFine }, hold: { _ in })
            for (_, y) in vertical(x: 0.99, from: 0.1, to: 0.9) { control.touchesChanged([.init(id: 1, x: 0.99, y: y)]) }
            control.touchesChanged([])
            return keys.withLock { [$0.whole, $0.fine] }
        }
        let slow = run(.volume, .slow)[0], normal = run(.volume, .normal)[0], fast = run(.volume, .fast)[0]
        XCTAssertTrue(slow < normal && normal < fast, "\(slow) \(normal) \(fast)")
        XCTAssertEqual(run(.volume, .normal, isFine: true), [0, normal])
        XCTAssertEqual(run(.brightness, .normal, isFine: true), [0, normal])
        XCTAssertEqual(run(.keyboardLight, .normal, isFine: true), [normal, 0])
    }

    func testScrollDirectionComesFromMacOSAndFromBrisa() throws {
        let name = "BrisaTests.\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        for system in [true, false] {
            defaults.set(system, forKey: "com.apple.swipescrolldirection")
            XCTAssertEqual(EdgeControl.isNatural(defaults: defaults), system)
            XCTAssertEqual(EdgeControl.isNatural(isReversed: true, defaults: defaults), !system)
        }
    }

    func testShortcutsSendOnlyTheirOwnModifiers() {
        var sent: [(key: Int64, flags: CGEventFlags, isDown: Bool)] = []
        let post: Shortcuts.Post = { sent.append(($0.getIntegerValueField(.keyboardEventKeycode), $0.flags.intersection([.maskCommand, .maskShift, .maskControl, .maskAlternate]), $0.type == .keyDown)) }
        func keys(_ run: () -> Void) -> [Int64] {
            sent = []
            run()
            XCTAssertEqual(sent.map(\.isDown), sent.indices.map { $0 % 2 == 0 }, "Cada tecla se suelta")
            return sent.filter(\.isDown).map(\.key)
        }
        XCTAssertEqual(keys { Shortcuts.tab(2, post: post) }, [48, 48])
        XCTAssertEqual(sent.last?.flags, .maskControl)
        _ = keys { Shortcuts.tab(-1, post: post) }
        XCTAssertEqual(sent.last?.flags, [.maskControl, .maskShift])
        XCTAssertEqual(keys { Shortcuts.undo(-1, post: post) }, [Int64(Shortcuts.key(for: "z") ?? 6)])
        XCTAssertEqual(sent.last?.flags, .maskCommand)
        _ = keys { Shortcuts.undo(1, post: post) }
        XCTAssertEqual(sent.last?.flags, [.maskCommand, .maskShift])
        XCTAssertEqual(keys { Shortcuts.cursor(1, byLines: false, post: post); Shortcuts.cursor(-1, byLines: false, post: post) }, [124, 123])
        XCTAssertEqual(keys { Shortcuts.cursor(1, byLines: true, post: post); Shortcuts.cursor(-1, byLines: true, post: post) }, [126, 125])
        XCTAssertEqual(sent.last?.flags, [])
        XCTAssertEqual(keys { Shortcuts.paste(post: post) }, [Int64(Shortcuts.key(for: "v") ?? 9)])
        XCTAssertEqual(sent.last?.flags, .maskCommand)
        var points: [Int64] = []
        Shortcuts.scroll(-12) { points.append($0.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)) }
        Shortcuts.scroll(0) { points.append($0.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)) }
        XCTAssertEqual(points, [-12])
    }

    /// «Invertir» no da la vuelta a lo que desplaza la propia Brisa.
    func testReversingLeavesOurOwnScrollAlone() throws {
        let tap = InputTap(options: .init(reversesMouse: true, reversesTrackpad: true))
        for (mark, expected) in [(Shortcuts.mark, Int64(9)), (0, -9)] {
            let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 9, wheel2: 0, wheel3: 0))
            event.setIntegerValueField(.eventSourceUserData, value: mark)
            XCTAssertTrue(tap.handle(.scrollWheel, event))
            XCTAssertEqual(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), expected)
        }
    }

    /// Con dos bordes que se juntan decide la dirección.
    func testNeighbouringEdgesDoNotMix() {
        func slide(_ points: (Double, Double)...) -> EdgeSlide.Output {
            var slide = EdgeSlide(edges: EdgeSlide.Edge.allCases), last = EdgeSlide.Output.none
            for point in points { last = slide.update([.init(id: 1, x: point.0, y: point.1)]) { true } }
            return last
        }
        XCTAssertEqual(slide((0.01, 0.01), (0.01, 0.05), (0.01, 0.1)), .slide(.left, steps: 1))
        XCTAssertEqual(slide((0.01, 0.01), (0.04, 0.01), (0.1, 0.01)), .slide(.bottom, steps: 1))
        XCTAssertEqual(slide((0.99, 0.99), (0.95, 0.99), (0.9, 0.99)), .slide(.top, steps: -1))
    }

    /// Cada toque: segundo en que empieza, lo que dura y dónde.
    private func corner(_ taps: [(at: Double, lasts: Double, x: Double, y: Double)], free: Bool = true) -> [CornerTap.Corner] {
        var tap = CornerTap(active: [.topRight, .bottomLeft]), result: [CornerTap.Corner] = []
        for (index, one) in taps.enumerated() {
            let touch = EdgeSlide.Touch(id: Int32(index), x: one.x, y: one.y)
            for time in [one.at, one.at + one.lasts] { _ = tap.update([touch], at: time) { free } }
            if let corner = tap.update([], at: one.at + one.lasts, canStart: { free }) { result.append(corner) }
        }
        return result
    }
    func testOnlyTwoQuickTapsInTheSameCornerCount() {
        XCTAssertEqual(corner([(0, 0.08, 0.97, 0.95), (0.2, 0.08, 0.96, 0.96)]), [.topRight])
        XCTAssertEqual(corner([(0, 0.08, 0.03, 0.03), (0.2, 0.08, 0.02, 0.05)]), [.bottomLeft])
        let cases: [(String, [(at: Double, lasts: Double, x: Double, y: Double)])] = [
            ("uno solo", [(0, 0.08, 0.97, 0.95)]), ("lentos", [(0, 0.08, 0.97, 0.95), (0.6, 0.08, 0.97, 0.95)]), ("largo", [(0, 0.08, 0.97, 0.95), (0.2, 0.5, 0.97, 0.95)]),
            ("apagada", [(0, 0.08, 0.03, 0.95), (0.2, 0.08, 0.03, 0.95)]), ("dentro", [(0, 0.08, 0.8, 0.8), (0.2, 0.08, 0.8, 0.8)]),
            ("dos esquinas", [(0, 0.08, 0.97, 0.95), (0.2, 0.08, 0.03, 0.03)]),
        ]
        for (name, taps) in cases { XCTAssertEqual(corner(taps), [], name) }
        XCTAssertEqual(corner([(0, 0.08, 0.97, 0.95), (0.2, 0.08, 0.97, 0.95)], free: false), [], "escribiendo")
        XCTAssertEqual(corner([(0, 0.08, 0.97, 0.95), (0.2, 0.08, 0.97, 0.95), (0.4, 0.08, 0.97, 0.95)]), [.topRight], "tres toques son una vez")
    }

    func testCornerTapsDoNotClickButPressesDo() {
        var tap = CornerTap(active: [.topRight])
        let finger = [EdgeSlide.Touch(id: 1, x: 0.97, y: 0.95)], away = [EdgeSlide.Touch(id: 2, x: 0.5, y: 0.5)]
        func update(_ touches: [EdgeSlide.Touch], _ time: Double) { _ = tap.update(touches, at: time) { true } }
        XCTAssertEqual(tap.click(at: 0), .pass)
        update(finger, 1)
        XCTAssertEqual(tap.click(at: 1.05), .wait)
        XCTAssertEqual(tap.click(at: 1.4), .pass, "Un dedo que se queda es que aprieta")
        update([], 1.1)
        XCTAssertEqual(tap.click(at: 1.12), .ignore)
        update(finger, 1.2)
        XCTAssertEqual(tap.click(at: 1.22), .ignore)
        update([], 1.3)
        XCTAssertEqual(tap.click(at: 1.31), .ignore)
        update(away, 1.4)
        XCTAssertEqual(tap.click(at: 1.41), .pass, "En otra parte vuelve a hacer clic")
    }

    /// El clic descartado se descarta entero: también cuando se suelta.
    func testTheClickOfACornerNeverArrives() throws {
        func click(_ type: CGEventType, _ button: CGMouseButton = .left) throws -> CGEvent {
            let event = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: button))
            event.setIntegerValueField(.mouseEventSubtype, value: Int64(NSEvent.EventSubtype.touch.rawValue))
            return event
        }
        let watch = CornerWatch(active: [.topRight]), finger = [EdgeSlide.Touch(id: 1, x: 0.97, y: 0.95)]
        let tap = InputTap(options: .init(edges: .init(corners: [.topRight: .mute])), corners: watch)
        XCTAssertTrue(tap.handle(.leftMouseDown, try click(.leftMouseDown)))
        XCTAssertTrue(tap.handle(.leftMouseUp, try click(.leftMouseUp)))
        _ = watch.update(finger) { true }
        _ = watch.update([]) { true }
        XCTAssertFalse(tap.handle(.leftMouseDown, try click(.leftMouseDown)))
        XCTAssertFalse(tap.handle(.leftMouseUp, try click(.leftMouseUp)))
        // Apretar con el dedo apoyado sí hace clic, y deja de contar como toque.
        _ = watch.update([.init(id: 2, x: 0.5, y: 0.5)]) { true }
        _ = watch.update([]) { true }
        _ = watch.update(finger) { true }
        XCTAssertTrue(tap.handle(.leftMouseDown, try click(.leftMouseDown)))
        XCTAssertTrue(tap.handle(.leftMouseUp, try click(.leftMouseUp)))
        XCTAssertNil(watch.update([]) { true })
    }

    func testASlideFromACornerInUseIsNotAnEdge() {
        let keys = Mutex(0)
        func run(_ actions: EdgeActions) -> Int {
            keys.withLock { $0 = 0 }
            let control = EdgeControl(actions, canStart: { true }, press: { _ in keys.withLock { $0 += 1 } }, hold: { _ in })
            for y in [0.98, 0.9, 0.8] { control.touchesChanged([.init(id: 1, x: 0.99, y: y)]) }
            control.touchesChanged([])
            return keys.withLock { $0 }
        }
        XCTAssertGreaterThan(run(.sides), 0)
        XCTAssertEqual(run(.init(edges: [.right: .volume], corners: [.topRight: .mute])), 0)
    }

    func testChosenActionsAreRememberedAndOldSettingsKept() throws {
        let name = "BrisaTests.bordes", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.removePersistentDomain(forName: name)
        XCTAssertEqual(EdgeActions.load(from: defaults), .sides)
        defaults.set(true, forKey: "edgesAreHorizontal")
        XCTAssertEqual(EdgeActions.load(from: defaults), .topAndBottom)
        for actions in [EdgeActions(edges: [.left: .seek, .top: .windows], corners: [.bottomRight: .lockScreen]), EdgeActions(edges: [.top: .scroll], speed: .fast),
                        EdgeActions(edges: [.top: .volume], apps: [.init(id: "b", name: "B", edges: [.top: .off, .left: .does(.tabs)]), .init(id: "a", name: "A", corners: [.topLeft: .does(.mute)])]), EdgeActions()] {
            actions.save(to: defaults)
            XCTAssertEqual(EdgeActions.load(from: defaults), actions)
        }
    }

    /// Lo que una versión más nueva guarde y esta no conozca queda como en todas.
    func testUnknownAppChoicesAreIgnored() throws {
        let name = "BrisaTests.\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        EdgeActions.sides.save(to: defaults)
        defaults.set([["id": "a", "name": "A", "edges": ["left": "teleport", "top": "off", "middle": "volume"]], ["name": "sin id"]], forKey: "edgeApps")
        XCTAssertEqual(EdgeActions.load(from: defaults).apps, [.init(id: "a", name: "A", edges: [.top: .off])])
    }

    func testAppsOnlyChangeWhatTheyChoose() {
        let actions = EdgeActions(edges: [.right: .volume, .left: .brightness], corners: [.topLeft: .mute],
                                  apps: [.init(id: "safari", name: "Safari", edges: [.right: .does(.scroll), .left: .off, .bottom: .does(.tabs)], corners: [.topRight: .does(.next)])])
        XCTAssertEqual(actions.resolved(for: "safari"), EdgeActions(edges: [.right: .scroll, .bottom: .tabs], corners: [.topLeft: .mute, .topRight: .next]))
        for other in ["notas", nil] { XCTAssertEqual(actions.resolved(for: other), EdgeActions(edges: actions.edges, corners: actions.corners)) }
        XCTAssertEqual(actions.slides, [.volume, .brightness, .scroll, .tabs])
        XCTAssertFalse(EdgeActions(apps: [.init(id: "a", name: "A", edges: [.top: .does(.tabs)])]).isEmpty)
        XCTAssertTrue(EdgeActions(apps: [.init(id: "a", name: "A", edges: [.top: .off])]).isEmpty)
    }

    /// Cuenta la app que estaba delante al apoyar el dedo, aunque cambie a mitad.
    func testTheFrontAppDecidesWhenTheGestureStarts() {
        let seen = Mutex<[EdgeControl.Command]>([]), keys = Mutex<[EdgeControl.Key]>([])
        let control = EdgeControl(.init(edges: [.right: .volume], apps: [.init(id: "safari", name: "Safari", edges: [.right: .does(.tabs)], corners: [.topRight: .does(.mute)])]),
                                  canStart: { true }, press: { key in keys.withLock { $0.append(key) } }, isFine: { false }, perform: { command in seen.withLock { $0.append(command) } }, hold: { _ in })
        func move(_ ys: Double...) { for y in ys { control.touchesChanged([.init(id: 1, x: 0.99, y: y)]) } }
        move(0.3, 0.4)
        control.frontChanged(to: "safari")
        move(0.46)
        control.touchesChanged([])
        XCTAssertEqual(keys.withLock { $0 }, [.soundUp, .soundUp], "El gesto empezado sigue igual")
        XCTAssertTrue(seen.withLock { $0 }.isEmpty)
        XCTAssertFalse(control.corners.contains(.init(id: 1, x: 0.99, y: 0.99)))
        move(0.3, 0.4)
        control.touchesChanged([])
        XCTAssertEqual(seen.withLock { $0 }, [.tabs(1)])
        XCTAssertTrue(control.corners.contains(.init(id: 1, x: 0.99, y: 0.99)))
        // Ida y vuelta sin tocar: no cambia nada.
        control.frontChanged(to: "notas")
        control.frontChanged(to: "safari")
        move(0.3, 0.4)
        control.touchesChanged([])
        XCTAssertEqual(seen.withLock { $0 }, [.tabs(1), .tabs(1)])
        control.frontChanged(to: nil)
        move(0.3, 0.4)
        XCTAssertEqual(keys.withLock { $0 }.count, 3)
    }

    // MARK: Hacia dentro

    /// Un dedo que pasa por esos puntos, a uno cada `every` segundos, y se levanta.
    private func flick(_ points: [(Double, Double)], every: Double = 0.02, edges: [EdgeSlide.Edge] = EdgeSlide.Edge.allCases, canStart: Bool = true) -> EdgeSlide.Edge? {
        var flick = InwardFlick(edges: edges)
        for (index, point) in points.enumerated() {
            XCTAssertNil(flick.update([.init(id: 1, x: point.0, y: point.1)], at: Double(index) * every) { canStart }, "Solo se sabe al levantar el dedo")
        }
        return flick.update([], at: Double(points.count) * every) { canStart }
    }

    func testInwardFlickWorksFromEveryEdge() {
        let path = [0.01, 0.06, 0.14, 0.22, 0.3]
        XCTAssertEqual(flick(path.map { ($0, 0.5) }), .left)
        XCTAssertEqual(flick(path.map { (1 - $0, 0.5) }), .right)
        XCTAssertEqual(flick(path.map { (0.5, $0) }), .bottom)
        XCTAssertEqual(flick(path.map { (0.5, 1 - $0) }), .top)
        XCTAssertNil(flick(path.map { ($0, 0.5) }, edges: [.right]), "Ese borde está apagado")
        XCTAssertNil(flick(path.map { ($0, 0.5) }, canStart: false))
    }

    func testMovingThePointerIsNotAnInwardFlick() {
        let path = [0.01, 0.06, 0.14, 0.22, 0.3]
        XCTAssertNil(flick(path.map { ($0, 0.5) }, every: 0.08), "Despacio")
        XCTAssertNil(flick(path.map { ($0 / 3, 0.5) }), "Corto")
        XCTAssertNil(flick(path.map { ($0, 0.5 + $0) }), "Torcido")
        XCTAssertNil(flick(path.map { ($0 + 0.2, 0.5) }), "No empieza en el borde")
        XCTAssertNil(flick((path + [0.2]).map { ($0, 0.5) }), "Vuelve atrás")
        XCTAssertNil(flick([0.3, 0.4, 0.5, 0.6, 0.7].map { (0.01, $0) }), "A lo largo del borde")
        XCTAssertNil(flick((path + Array(repeating: 0.3, count: 12)).map { ($0, 0.5) }), "Se queda apoyado")
    }

    /// Lo que distingue el gesto de llevar el puntero a un sitio: el dedo se levanta en marcha, sin frenar.
    func testOnlyAFingerLiftedInMotionCounts() {
        let steps = (0...20).map { Double($0) / 20 }
        func inward(_ shape: (Double) -> Double) -> [(Double, Double)] { steps.map { (0.01 + shape($0) * 0.25, 0.5 + shape($0) * 0.08) } }
        XCTAssertEqual(flick(inward { $0 }, every: 0.008), .left)
        XCTAssertEqual(flick(inward { $0 * $0 }, every: 0.008), .left)
        XCTAssertNil(flick(inward { $0 * $0 * $0 * (10 - 15 * $0 + 6 * $0 * $0) }, every: 0.008), "Frena al llegar")
        let waiting = Array(repeating: (0.01, 0.5), count: 30)
        XCTAssertEqual(flick(waiting + inward { $0 }, every: 0.008), .left, "Puede esperar un momento en el borde")
        XCTAssertNil(flick(waiting + waiting + waiting + inward { $0 }, every: 0.008), "Un dedo apoyado ahí no")
    }

    func testThePointerIsOnlyPutBackWhenNeeded() {
        let held = Mutex(0), place = Mutex(CGPoint(x: 30, y: 40))
        let control = EdgeControl(.init(edges: [.left: .volume]), canStart: { true }, press: { _ in }, isFine: { false }, hold: { point in if point != nil { held.withLock { $0 += 1 } } }, pointer: { place.withLock { $0 } })
        func slide(_ range: Range<Int>) { for index in range { control.touchesChanged([.init(id: 1, x: 0.01, y: 0.1 + Double(index) * 0.01)], at: Double(index) * 0.01) } }
        slide(0..<58)
        let quiet = held.withLock { $0 }
        XCTAssertTrue(4...6 ~= quiet, "Medio segundo, a uno cada décima: \(quiet)")
        place.withLock { $0.x = 50 }
        slide(58..<59)
        XCTAssertEqual(held.withLock { $0 }, quiet + 1, "Si se mueve, enseguida")
        control.touchesChanged([], at: 1)
    }

    /// No se ve al puntero ir y volver, y nunca se queda escondido.
    func testThePointerIsHiddenOnlyWhileItLooksLikeAFlick() {
        let seen = Mutex<[String]>([])
        let control = EdgeControl(.init(flicks: [.left: .notes]), canStart: { true }, press: { _ in }, isFine: { false }, perform: { _ in seen.withLock { $0.append("notas") } },
                                  hold: { point in if point != nil { seen.withLock { $0.append("vuelve") } } }, pointer: { .zero }, cover: { hides in seen.withLock { $0.append(hides ? "esconde" : "enseña") } })
        func run(_ xs: [Double], every: Double) -> [String] {
            seen.withLock { $0 = [] }
            for (index, x) in xs.enumerated() { control.touchesChanged([.init(id: 1, x: x, y: 0.5)], at: Double(index) * every) }
            control.touchesChanged([], at: Double(xs.count) * every)
            return seen.withLock { $0 }
        }
        let steady = [0.01, 0.06, 0.14, 0.22, 0.3]
        XCTAssertEqual(run(steady, every: 0.02), ["esconde", "vuelve", "enseña", "notas"], "Reaparece ya en su sitio")
        XCTAssertEqual(run(steady + [0.302, 0.303, 0.303, 0.303, 0.303], every: 0.02), ["esconde", "enseña"], "Frena: era el puntero")
        XCTAssertEqual(run(Array(steady.prefix(2)), every: 0.02), ["esconde", "enseña"], "Se queda corto")
        XCTAssertEqual(run((0..<40).map { 0.01 + Double($0) * 0.005 }, every: 0.02), [], "Despacio ni se esconde")
    }

    func testAnInwardFlickPutsThePointerBackAndAsksOnce() {
        let held = Mutex<[CGPoint?]>([]), asked = Mutex(0)
        let control = EdgeControl(.init(edges: [.left: .volume], corners: [.topRight: .mute], flicks: [.left: .notes]), canStart: { asked.withLock { $0 += 1 }; return true }, press: { _ in },
                                  isFine: { false }, hold: { point in held.withLock { $0.append(point) } }, pointer: { CGPoint(x: 30, y: 40) })
        for (index, x) in [0.01, 0.06, 0.14, 0.22, 0.3].enumerated() { control.touchesChanged([.init(id: 1, x: x, y: 0.5)], at: Double(index) * 0.02) }
        control.touchesChanged([], at: 0.1)
        XCTAssertEqual(held.withLock { $0 }, [CGPoint(x: 30, y: 40), nil])
        XCTAssertEqual(asked.withLock { $0 }, 1)
    }

    /// Con dos dedos es el centro de notificaciones de macOS.
    func testTwoFingersAreNeverAnInwardFlick() {
        var flick = InwardFlick(edges: [.right])
        _ = flick.update([.init(id: 1, x: 0.99, y: 0.5)], at: 0) { true }
        _ = flick.update([.init(id: 1, x: 0.9, y: 0.5), .init(id: 2, x: 0.95, y: 0.6)], at: 0.02) { true }
        _ = flick.update([.init(id: 1, x: 0.7, y: 0.5)], at: 0.04) { true }
        XCTAssertNil(flick.update([], at: 0.06) { true })
    }

    func testInwardFlickAndSlideDoNotMix() {
        let keys = Mutex<[EdgeControl.Key]>([]), seen = Mutex<[EdgeControl.Command]>([])
        let control = EdgeControl(.init(edges: [.right: .volume], corners: [.topRight: .mute], flicks: [.right: .notes]), canStart: { true }, press: { key in keys.withLock { $0.append(key) } },
                                  isFine: { false }, perform: { command in seen.withLock { $0.append(command) } }, hold: { _ in })
        func run(_ points: [(Double, Double)]) {
            for (index, point) in points.enumerated() { control.touchesChanged([.init(id: 1, x: point.0, y: point.1)], at: Double(index) * 0.02) }
            control.touchesChanged([], at: Double(points.count) * 0.02)
        }
        run([0.3, 0.36, 0.42, 0.5].map { (0.99, $0) })
        XCTAssertFalse(keys.withLock { $0 }.isEmpty)
        XCTAssertTrue(seen.withLock { $0 }.isEmpty)
        keys.withLock { $0 = [] }
        for _ in 0..<2 { run([0.99, 0.94, 0.86, 0.78, 0.7].map { ($0, 0.5) }) }
        XCTAssertEqual(seen.withLock { $0 }, [.notes, .notes])
        run([0.99, 0.94, 0.86, 0.78, 0.7].map { ($0, 0.99) })
        XCTAssertEqual(seen.withLock { $0 }.count, 2, "Empieza en una esquina en uso")
        XCTAssertTrue(keys.withLock { $0 }.isEmpty)
    }

    func testInwardFlicksAreOffUntilChosenAndSaved() throws {
        let name = "BrisaTests.\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertTrue(EdgeActions.load(from: defaults).flicks.isEmpty)
        let actions = EdgeActions(flicks: [.left: .notes])
        XCTAssertFalse(actions.isEmpty)
        actions.save(to: defaults)
        XCTAssertEqual(EdgeActions.load(from: defaults), actions)
        XCTAssertEqual(actions.resolved(for: "a").flicks, [.left: .notes])
    }

    // MARK: Bloqueo del teclado

    @MainActor func testKeyboardLockDropsKeysAndNothingElse() throws {
        let lock = KeyboardLock(held: [55])
        func key(_ code: CGKeyCode, _ isDown: Bool) throws -> CGEvent { try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown)) }
        XCTAssertFalse(lock.handle(.keyDown, try key(0, true)))
        XCTAssertFalse(lock.handle(.keyUp, try key(0, false)))
        XCTAssertFalse(lock.handle(.flagsChanged, try key(56, true)))
        // Una que ya estaba pulsada se puede soltar, una vez.
        XCTAssertTrue(lock.handle(.flagsChanged, try key(55, false)))
        XCTAssertFalse(lock.handle(.flagsChanged, try key(55, true)))
        let click = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left))
        XCTAssertTrue(lock.handle(.leftMouseDown, click))
        func system(_ subtype: Int16) throws -> CGEvent {
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: subtype, data1: 0, data2: -1)
            let copy = try XCTUnwrap(event?.cgEvent)
            copy.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
            return copy
        }
        XCTAssertFalse(lock.handle(KeyboardLock.systemDefined, try system(8)))
        // Los botones del ratón también llegan como evento del sistema.
        XCTAssertTrue(lock.handle(KeyboardLock.systemDefined, try system(7)))
    }

    /// Safari contesta 200 cuando rechaza el salto; una app que no lo ofrece, 2.
    func testSkipFallsBackOnlyWhenTheAppRefuses() {
        XCTAssertTrue(MediaSeek.accepts(error: 0, statuses: [0]))
        XCTAssertFalse(MediaSeek.accepts(error: 0, statuses: [200]))
        XCTAssertFalse(MediaSeek.accepts(error: 0, statuses: [2]))
        XCTAssertFalse(MediaSeek.accepts(error: 0, statuses: []))
        XCTAssertFalse(MediaSeek.accepts(error: 5, statuses: [0]))
    }

    func testVideoBarMovesInStepsOfFiveSeconds() {
        XCTAssertEqual([5, -5, 10, -15, 1].map(VideoBar.presses(for:)), [1, 1, 2, 3, 1])
    }

    func testFullScreenIsReadFromTheMainDisplay() {
        func display(_ id: String, _ type: Int) -> [String: Any] { ["Display Identifier": id, "Current Space": ["type": type]] }
        XCTAssertTrue(Spaces.isFullScreen([display("A", 4)], main: "A"))
        XCTAssertFalse(Spaces.isFullScreen([display("A", 0)], main: "A"))
        XCTAssertFalse(Spaces.isFullScreen([display("B", 4), display("A", 0)], main: "A"))
        XCTAssertTrue(Spaces.isFullScreen([display("Main", 4)], main: "A"))
        XCTAssertFalse(Spaces.isFullScreen([], main: "A"))
    }

    // MARK: Iconos de la barra de menús

    /// Como los guarda macOS: la app, lo que sabe de ella y otra vez.
    private final class FakeBar: @unchecked Sendable {
        var data = Data(), writes = 0, isBroken = false
        init(_ apps: [(String, Bool)]) throws {
            var list: [Any] = []
            for (id, isAllowed) in apps { list += [["bundle": ["_0": id]], ["isAllowed": isAllowed, "location": ["bundle": ["_0": id]], "extra": 7] as [String: Any]] as [Any] }
            list += [["other": "x"], ["isAllowed": true]] as [Any]
            data = try PropertyListSerialization.data(fromPropertyList: list, format: .binary, options: 0)
        }
        var store: MenuBarStore { MenuBarStore { self.data } write: { if !self.isBroken { (self.data, self.writes) = ($0, self.writes + 1) } } }
    }
    private func hider(_ bar: FakeBar, _ name: String = #function) throws -> MenuBarHider {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        return MenuBarHider(store: bar.store, defaults: defaults)
    }

    func testHidingAnIconAndBringingItBackLeavesTheBarAsItWas() throws {
        let bar = try FakeBar([("a", true), ("b", true), ("off", false)]), hider = try hider(bar)
        let before = try PropertyListSerialization.propertyList(from: bar.data, format: nil) as? NSArray
        try hider.hide(["a"])
        XCTAssertEqual(try hider.states(), ["a": false, "b": true, "off": false])
        XCTAssertEqual(hider.owned, ["a"])
        try hider.show()
        XCTAssertEqual(try PropertyListSerialization.propertyList(from: bar.data, format: nil) as? NSArray, before)
        XCTAssertEqual(hider.owned, [])
    }

    func testIconsTurnedOffInSystemSettingsAreNeverTurnedOn() throws {
        let bar = try FakeBar([("a", true), ("off", false)]), hider = try hider(bar)
        try hider.hide(["a", "off", "missing"])
        XCTAssertEqual(hider.owned, ["a"])
        try hider.show()
        XCTAssertEqual(try hider.states(), ["a": true, "off": false])
    }

    func testChangingWhichIconsAreHiddenBringsBackTheRest() throws {
        let bar = try FakeBar([("a", true), ("b", true)]), hider = try hider(bar)
        try hider.hide(["a"])
        try hider.hide(["b"])
        XCTAssertEqual(try hider.states(), ["a": true, "b": false])
        XCTAssertEqual(hider.owned, ["b"])
        // Repetirlo no escribe nada.
        let writes = bar.writes
        try hider.hide(["b"])
        XCTAssertEqual(bar.writes, writes)
    }

    func testAfterAnUnexpectedQuitTheHiddenIconsAreStillKnown() throws {
        let bar = try FakeBar([("a", true)]), first = try hider(bar)
        try first.hide(["a"])
        let next = MenuBarHider(store: bar.store, defaults: first.defaults)
        try next.show()
        XCTAssertEqual(try next.states(), ["a": true])
    }

    func testIfMacOSDoesNotSaveTheChangeItIsAnError() throws {
        let bar = try FakeBar([("a", true)]), hider = try hider(bar)
        bar.isBroken = true
        XCTAssertThrowsError(try hider.hide(["a"]))
        // Sigue apuntado, por si el cambio llegó a hacerse.
        XCTAssertEqual(hider.owned, ["a"])
        bar.data = Data("nada".utf8)
        XCTAssertThrowsError(try hider.show())
        XCTAssertEqual(hider.owned, ["a"])
    }

    func testAnIconMissingFromTheListIsAddedAndRemovedAtTheEnd() throws {
        let bar = try FakeBar([("a", true)]), hider = try hider(bar)
        let before = try PropertyListSerialization.propertyList(from: bar.data, format: nil) as? NSArray
        try hider.add("a")
        XCTAssertEqual(bar.writes, 0)
        try hider.add("notice")
        XCTAssertEqual(try hider.states(), ["a": true, "notice": true])
        try hider.hide(["a", "notice"])
        XCTAssertEqual(try hider.states(), ["a": false, "notice": false])
        // Tras un cierre de golpe también se sabe qué añadió.
        let next = MenuBarHider(store: bar.store, defaults: hider.defaults)
        try next.show()
        try next.removeAdded()
        XCTAssertEqual(try PropertyListSerialization.propertyList(from: bar.data, format: nil) as? NSArray, before)
        XCTAssertEqual(next.added, [])
    }

    private final class FakeSystem: @unchecked Sendable {
        var values: [SystemIcon: Int], writes = 0, isBroken = false
        init(_ values: [SystemIcon: Int]) { self.values = values }
        var store: SystemIconStore { SystemIconStore { self.values[$0] } write: { if !self.isBroken { (self.values[$0], self.writes) = ($1, self.writes + 1) } } }
    }
    private func hider(_ bar: FakeSystem, _ name: String = #function) throws -> SystemIconHider {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        return SystemIconHider(store: bar.store, defaults: defaults)
    }

    func testAppleIconsGoBackToExactlyHowTheyWere() throws {
        let before: [SystemIcon: Int] = [.wifi: 2, .battery: 24, .sound: 18], bar = FakeSystem(before), hider = try hider(bar)
        let chosen: Set<SystemIcon> = [.wifi, .battery, .sound, .bluetooth]
        try hider.hide(chosen)
        XCTAssertEqual(bar.values, [.wifi: 8, .battery: 24, .sound: 24, .bluetooth: 8])
        // Con la flecha salen todos, también los que ya estaban quitados.
        try hider.show()
        XCTAssertEqual(bar.values, [.wifi: 2, .battery: 18, .sound: 18, .bluetooth: 18])
        try hider.hide(chosen)
        let writes = bar.writes
        try hider.hide(chosen)
        XCTAssertEqual(bar.writes, writes)
        try hider.restore()
        XCTAssertEqual(bar.values, before)
        XCTAssertEqual(hider.owned, [])
    }

    func testAppleIconsNoLongerChosenGoBackAndTheRestStayHidden() throws {
        let bar = FakeSystem([.wifi: 2]), hider = try hider(bar)
        try hider.hide([.wifi, .sound])
        try hider.hide([.sound])
        XCTAssertEqual(bar.values, [.wifi: 2, .sound: 8])
        XCTAssertEqual(hider.owned, [.sound])
    }

    func testAfterAnUnexpectedQuitAppleIconsGoBack() throws {
        for isShown in [false, true] {
            let bar = FakeSystem([.battery: 24]), first = try hider(bar)
            try first.hide([.battery, .wifi])
            if isShown { try first.show() }
            try SystemIconHider(store: bar.store, defaults: first.defaults).restore()
            XCTAssertEqual(bar.values, [.battery: 24])
        }
    }

    func testAChangeMadeInSystemSettingsWins() throws {
        let bar = FakeSystem([.wifi: 8]), hider = try hider(bar)
        try hider.hide([.wifi])
        bar.values[.wifi] = 2
        try hider.restore()
        XCTAssertEqual(bar.values, [.wifi: 2])
    }

    func testIfMacOSDoesNotSaveAnAppleIconItIsAnError() throws {
        let bar = FakeSystem([.wifi: 2]), hider = try hider(bar)
        bar.isBroken = true
        XCTAssertThrowsError(try hider.hide([.wifi]))
        XCTAssertEqual(hider.owned, [.wifi])
    }

    /// Al tocar el dibujo con la utilidad apagada: elegir algo la enciende; quitarlo, no.
    func testOnlySomethingNewTurnsTheEdgesOn() {
        let base = EdgeActions(edges: [.left: .volume, .top: .tabs], corners: [.topLeft: .mute], apps: [.init(id: "a", name: "A", edges: [.left: .does(.seek)])])
        XCTAssertFalse(base.adds(to: base))
        XCTAssertTrue(base.adds(to: EdgeActions()))
        var less = base
        less.edges[.top] = nil
        less.corners = [:]
        less.apps = []
        XCTAssertFalse(less.adds(to: base))
        less.edges[.left] = .brightness
        XCTAssertTrue(less.adds(to: base))
        var app = base
        app.apps[0].edges[.left] = .off
        XCTAssertFalse(app.adds(to: base))
        app.apps[0].corners[.topLeft] = .does(.next)
        XCTAssertTrue(app.adds(to: base))
    }
}
