import Foundation

/// Decide si lo que se arrastra son archivos que se acercan al bolsillo. Las posiciones ya las da macOS; el portapapeles del
/// arrastre se mira una vez al entrar en la zona y otra al soltar, no en cada movimiento.
struct DragApproach {
    /// Cuánto se nota la cercanía hacia dentro de la pantalla, y por encima y por debajo de las pestañas.
    static let reach = 80.0, slack = 50.0

    /// El último arrastre conocido: el portapapeles guarda los archivos después de soltarlos, y mover una ventana no es traerlos.
    private var seen: Int
    private var gesture: Int?
    /// Lo que se coge ya dentro de la zona, como un icono del escritorio, no cuenta hasta que sale de ella.
    private var cameFromOutside = false
    private var isInside = false
    private(set) var isNear = false

    init(seen: Int) { self.seen = seen }

    static func zone(around tabs: CGRect, isOnLeft: Bool) -> CGRect {
        CGRect(x: isOnLeft ? tabs.minX : tabs.maxX - max(reach, tabs.width), y: tabs.minY - slack, width: max(reach, tabs.width), height: tabs.height + 2 * slack)
    }

    /// `count` cambia cada vez que algo empieza a arrastrarse entre apps.
    mutating func moved(to place: CGPoint, in zone: CGRect, gesture: Int, count: () -> Int, hasFiles: () -> Bool) {
        if gesture != self.gesture { (self.gesture, cameFromOutside, isInside, isNear) = (gesture, false, false, false) }
        // Con el borde incluido: ahí es donde se para el puntero.
        let isIn = place.x >= zone.minX && place.x <= zone.maxX && place.y >= zone.minY && place.y <= zone.maxY
        guard isIn != isInside || !isIn else { return }
        isInside = isIn
        if !isIn { (cameFromOutside, isNear) = (true, false) } else if cameFromOutside { isNear = count() != seen && hasFiles() }
    }

    /// Un clic sin arrastrar no mira nada.
    mutating func released(count: () -> Int) {
        guard gesture != nil else { return }
        (gesture, isInside, isNear) = (nil, false, false)
        seen = count()
    }
}
