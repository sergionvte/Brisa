import CoreGraphics
import Foundation

/// Los deslizamientos de tres dedos que entiende el Dock: cambiar de escritorio, Mission Control y App Exposé.
/// Apple no documenta estos eventos. macOS 26 lee los campos del evento; macOS 27, el registro del sensor que lleva adjunto.
struct DockSwipe {
    enum Axis: UInt16 { case horizontal = 1, vertical = 2 }
    enum Phase: UInt32 { case began = 1, changed = 2, ended = 4 }

    let axis: Axis
    /// Cuánto se ha avanzado: 1 es un escritorio entero. Positivo hacia la derecha o hacia arriba.
    private(set) var progress = 0.0

    init(axis: Axis) { self.axis = axis }

    mutating func advance(by delta: Double, phase: Phase) -> [CGEvent] {
        progress += delta
        return events(phase, speed: 0)
    }

    /// Al soltar, la velocidad decide si se completa el cambio o se vuelve atrás.
    func end(adding delta: Double = 0, speed: Double) -> [CGEvent] {
        var last = self
        last.progress += delta
        return last.events(.ended, speed: speed)
    }

    private func events(_ phase: Phase, speed: Double) -> [CGEvent] {
        guard let swipe = CGEvent(source: nil), let gesture = CGEvent(source: nil) else { return [] }
        swipe[55] = 30
        swipe[110] = 23
        swipe[132] = Double(phase.rawValue)
        swipe[134] = Double(phase.rawValue)
        swipe[123] = Double(axis.rawValue)
        swipe[165] = Double(axis.rawValue)
        swipe[124] = progress
        swipe[135] = Double(Float(progress).bitPattern)
        let kind = Double(Float(bitPattern: UInt32(axis.rawValue)))
        swipe[119] = kind
        swipe[139] = kind
        if phase == .ended {
            swipe[129] = speed
            swipe[130] = speed
        }
        gesture[55] = 29
        guard let complete = swipe.attaching(record(phase, speed: speed), as: 4205) else { return [] }
        // El Dock solo actúa si recibe los dos.
        return [complete, gesture]
    }

    /// El registro que enviaría el sensor: cabecera, gesto y, al soltar, velocidad.
    func record(_ phase: Phase, speed: Double, at time: UInt64 = mach_absolute_time()) -> Data {
        var data = Data()
        func add(_ value: some FixedWidthInteger) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func add(fixed value: Double) { add(Int32(clamping: Int64((value * 65536).rounded(.awayFromZero)))) }
        let isEnd = phase == .ended
        add(time)
        add(UInt64(0)) // sensor
        add(UInt32(0)) // opciones
        add(UInt32(0)) // atributos
        add(UInt32(isEnd ? 2 : 1)) // partes que siguen

        add(UInt32(40)) // tamaño
        add(UInt32(23)) // gesto
        add(phase.rawValue << 24)
        add(UInt32(0)) // nivel
        for _ in 0..<3 { add(UInt32(0)) } // posición
        add(UInt32(0)) // dedos
        add(axis.rawValue)
        add(UInt16(3)) // para el Dock
        add(fixed: progress)
        guard isEnd else { return data }

        add(UInt32(28)) // tamaño
        add(UInt32(9)) // velocidad
        add(UInt32(0)) // opciones
        add(UInt32(1)) // nivel
        add(fixed: axis == .horizontal ? speed : 0)
        add(fixed: axis == .vertical ? speed : 0)
        add(UInt32(0))
        return data
    }
}

private extension CGEvent {
    subscript(field: UInt32) -> Double {
        get { CGEventField(rawValue: field).map(getDoubleValueField) ?? 0 }
        set { if let field = CGEventField(rawValue: field) { setDoubleValueField(field, value: newValue) } }
    }

    /// No hay función para este campo, así que se añade al evento ya convertido en datos: longitud, campo y contenido.
    func attaching(_ record: Data, as field: UInt16) -> CGEvent? {
        guard var bytes = data as Data? else { return nil }
        for value in [UInt16(record.count), field] { withUnsafeBytes(of: value.bigEndian) { bytes.append(contentsOf: $0) } }
        return CGEvent(withDataAllocator: nil, data: (bytes + record) as CFData)
    }
}

extension DockSwipe {
    private static let queue = DispatchQueue(label: "Brisa: cambiar de escritorio", qos: .userInteractive)

    /// Pasa un escritorio entero, con la misma animación que con los dedos. `direction` es 1 hacia la derecha y -1 hacia la izquierda.
    static func switchDesktop(_ direction: Int, post: @escaping @Sendable (CGEvent) -> Void = { $0.post(tap: .cgSessionEventTap) }) {
        queue.async {
            let steps = 14, total = Spaces.span() * Double(direction)
            var swipe = DockSwipe(axis: .horizontal)
            for step in 1...steps {
                swipe.advance(by: total / Double(steps), phase: step == 1 ? .began : .changed).forEach(post)
                usleep(8000)
            }
            swipe.end(speed: 0).forEach(post)
        }
    }
}
