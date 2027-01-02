import SwiftUI

/// Siempre está presente, así que también se encarga de abrir la ventana al arrancar.
struct MenuBarIcon: View {
    /// La racha y, debajo, una línea más corta. En un solo color, que macOS adapta a la barra.
    private static let gust: NSImage = {
        let image = NSImage(size: NSSize(width: 19, height: 16), flipped: true) { _ in
            var path = Gust(lineWidth: 1.9, radius: 3.7).path(in: CGRect(x: 0.5, y: 1, width: 18, height: 10))
            path.addPath(Path(roundedRect: CGRect(x: 0.5, y: 13, width: 10.5, height: 1.9), cornerRadius: 0.95))
            NSColor.black.setFill()
            NSBezierPath(cgPath: path.cgPath).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    @Environment(Monitor.self) private var monitor
    @Environment(Utilities.self) private var utilities
    @Environment(\.openWindow) private var openWindow

    private let countdown = Countdown.shared

    /// Si el icono avisa de la memoria o se queda siempre igual. Se elige en Ajustes.
    static let warnsKey = "menuBarIconWarns"
    @AppStorage(warnsKey) private var warns = true

    /// Solo una memoria al límite tapa la taza: si no, parecería que ya no se mantiene despierto.
    private var symbol: String? {
        let pressure = warns ? monitor.pressure : .normal
        // Que se vea por qué no se puede escribir, y dónde arreglarlo.
        if utilities.isKeyboardLocked { return "keyboard.fill" }
        if utilities.isAwake && pressure != .critical { return "cup.and.saucer.fill" }
        return pressure == .normal ? nil : pressure.symbol
    }

    var body: some View {
        HStack(spacing: 4) {
            symbol.map { Image(systemName: $0) } ?? Image(nsImage: Self.gust)
            if countdown.end != nil { Text(Countdown.text(countdown.minutesLeft)) }
        }
            .accessibilityLabel("Brisa. " + monitor.pressure.headline + (utilities.isAwake ? ". " + String(localized: "Manteniendo el Mac despierto") : "") + (utilities.isKeyboardLocked ? ". " + String(localized: "Teclado bloqueado") : ""))
            .task {
                AppDelegate.openMainWindow = {
                    AppDelegate.showInDock()
                    openWindow(id: "main")
                }
                AppDelegate.openAtLaunch()
            }
    }
}

/// Tres páginas del mismo tamaño: principal, Memoria y Ordenar. Si algo no cabe se desplaza su lista, nunca el panel,
/// porque macOS da un salto al cambiarlo de alto. Solo depende de las utilidades elegidas, que se cambian en la ventana. Mide cada segundo mientras está abierto; el ritmo lo marca `Monitor`.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let panel = MenuPanel.shared, store = OrganizerStore.shared

    /// Las páginas de dentro llegan por la derecha y se van por donde vinieron.
    private func turn(_ side: HorizontalEdge) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(x: side == .leading ? -28 : 28))
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let quick = store.quick { MenuOrganizePage(quick: quick).transition(turn(.trailing)) }
            else if panel.showsApps { MenuMemoryPage().transition(turn(.trailing)) }
            else { MenuHomePage().transition(turn(.leading)) }
        }
        .animation(.smooth(duration: 0.24), value: store.quick != nil || panel.showsApps)
        .padding(12).frame(width: 340, height: UtilityGrid.panelHeight, alignment: .top)
        .background { Backdrop(theme: theme) }
        .background { PanelProbe() }
        .task { if !model.hasScanned { await model.scan() } }
    }
}

/// Abre la ventana en una sección y cierra el panel.
struct OpenInBrisa {
    let dismiss: DismissAction
    @MainActor func callAsFunction(_ section: AppSection?, _ utility: Utility? = nil) {
        AppDelegate.open(section, utility)
        dismiss()
    }
}
extension EnvironmentValues { var openInBrisa: OpenInBrisa { OpenInBrisa(dismiss: dismiss) } }

/// Ajustes del Sistema, en un apartado de Privacidad y seguridad.
@MainActor func openPrivacySettings(_ pane: String) {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
}

// MARK: Página principal

private struct MenuHomePage: View {
    @Environment(\.openInBrisa) private var open

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 20) {
                Status()
                VStack(spacing: 8) {
                    FolderPicker()
                    CleanRow()
                }
                if UtilityGrid.rows > 0 { UtilityGrid() }
            }
            Spacer(minLength: 0)
            Measures().padding(.bottom, 4)
            Button { open(nil) } label: { Text("Abrir Brisa").frame(maxWidth: .infinity) }.buttonStyle(.pill).controlSize(.large)
        }
    }
}

private struct Status: View {
    @Environment(Monitor.self) private var monitor
    private let countdown = Countdown.shared
    private var timer: Date? { monitor.pressure.isTight ? nil : countdown.end }
    @Environment(\.openInBrisa) private var open

    var body: some View {
        // El título tiene el ancho entero: «La memoria está al límite» no cabe junto al botón.
        Group {
            // Con la memoria justa, ese aviso va antes; el temporizador sigue en «Más opciones».
            if let end = timer { MenuHeading(title: String(localized: "Temporizador: \(Countdown.text(countdown.minutesLeft))"), line: String(localized: "Acaba: \(end.formatted(date: .omitted, time: .shortened))")) } else { PressureHeading(pressure: monitor.pressure) }
        }
            .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                if monitor.pressure.isTight { Button("Ver apps") { MenuPanel.shared.showsApps = true }.buttonStyle(.pill) } else if timer != nil {
                    Button("Quitar") { countdown.stop() }.buttonStyle(.pill).accessibilityLabel("Quitar el temporizador")
                }
            }
            .overlay(alignment: .topTrailing) {
                Menu("Más opciones", systemImage: "ellipsis") {
                    Button("Ajustes…") { open(.settings) }
                    Button("Buscar actualizaciones…") {
                        open(.settings)
                        Updates.shared.check()
                    }
                    if Countdown.shared.end != nil { Button("Quitar el temporizador") { Countdown.shared.stop() } }
                    Button("Salir de Brisa") { NSApp.terminate(nil) }
                }
                .menuStyle(.button).buttonStyle(IconStyle()).menuIndicator(.hidden).fixedSize().help("Más opciones").offset(y: -5)
            }
            .padding(.leading, 4)
    }
}

/// Lo decide macOS según lo que le cuesta atender a las apps, no el porcentaje ocupado.
struct PressureHeading: View {
    let pressure: MemorySnapshot.Pressure
    var body: some View {
        MenuHeading(title: pressure.headline, line: pressure.advice, isCaution: pressure.isTight)
    }
}

private struct FolderPicker: View {
    private let store = OrganizerStore.shared

    var body: some View {
        VStack(spacing: 8) {
            FoldersTitle(isSmall: true).padding(.horizontal, 4)
            HStack(spacing: 8) {
                ForEach(KnownFolder.quick) { folder in
                    FolderButton(folder: folder, size: .menu) { Task { await store.prepare(folder) } }
                }
            }
            .disabled(store.isWorking)
        }
    }
}

/// La fila se queda aunque no haya nada: así el resto no se mueve de sitio.
private struct CleanRow: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @Environment(\.openInBrisa) private var open

    var body: some View {
        // Lo mismo que dice Inicio.
        let offer = Offer(model), shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let (title, line, bytes) = switch offer {
        case .safe: (String(localized: "Limpiar \(model.suggestedBytes.asSize)"), String(localized: "Cachés y archivos que sobran"), model.suggestedBytes)
        case .review: (String(localized: "Hasta \(model.split.review.bytes.asSize) por revisar"), String(localized: "Tú eliges qué se borra."), model.split.review.bytes)
        case .upToDate: (String(localized: "Poco que limpiar"), String(localized: "Tu Mac está al día"), Int64(0))
        case .looking: (String(localized: "Mirando tu Mac…"), String(localized: "Solo mira, no toca nada."), Int64(0))
        }
        HStack(spacing: 10) {
            IconView(icon: .clean, size: 22).frame(width: 28, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lettering(.strong)
                Text(line).lettering(.caption).foregroundStyle(Palette.muted)
            }
            .lineLimit(1).accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if bytes > 0 {
                Button("Revisar") {
                    if offer == .safe { model.selectSuggested() } else { model.opensReview = true }
                    UserDefaults.standard.set(CleanTab.system.rawValue, forKey: "cleanTab")
                    open(.clean)
                }
                .buttonStyle(.pill).fixedSize().help("Se abre en Brisa").accessibilityLabel("Revisar \(bytes.asSize)")
            }
        }
        // Las mismas esquinas que las carpetas de encima.
        .frame(height: 32).padding(10).environment(\.isOnCard, true).background(theme.card, in: shape).contrastBorder(shape)
    }
}

/// Los interruptores elegidos en Utilidades, en dos filas de cuatro como mucho.
private struct UtilityGrid: View {
    private static let columns = 4, row = 78.0, gap = 12.0
    static var rows: Int { (ToolsMenu.shared.utilities.count + columns - 1) / columns }
    /// 524 con dos filas; cada una que falta se lleva su hueco.
    static var panelHeight: Double {
        switch rows {
        case 0: 524 - 2 * row - gap - 20
        case 1: 524 - row - gap
        default: 524
        }
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 4), count: Self.columns), spacing: Self.gap) { ForEach(ToolsMenu.shared.utilities) { UtilityCell(utility: $0) } }
    }
}

private struct UtilityCell: View {
    @Environment(\.openInBrisa) private var open
    let utility: Utility
    @State private var isHovering = false

    /// En el panel solo cabe un par de palabras.
    private var status: String? {
        switch utility {
        case .awake: Utilities.shared.awakeUntil.map { String(localized: "Hasta \($0.formatted(date: .omitted, time: .shortened))") }
        case .keyboard: Utilities.shared.keyboardGetsThrough ? String(localized: "No del todo") : String(localized: "Bloqueado")
        default: nil
        }
    }

    var body: some View {
        let isOn = utility.isOn, isBlocked = utility.isBlocked, name = utility.name
        let status = isBlocked ? String(localized: "Falta permiso") : isOn ? status : nil
        Button {
            // Sin permiso no hace nada: pulsar lleva a darlo, no a apagarla.
            if isBlocked { openPrivacySettings(utility.permissionPane) } else { utility.isOn.toggle() }
        } label: {
            VStack(spacing: 5) {
                Glyph(icon: utility.icon, size: 44, fill: isBlocked ? .caution : isOn ? .on : .neutral, isWindy: true)
                    .environment(\.isOnCard, isHovering)
                    .opacity(isHovering && isOn ? 0.88 : 1).animation(.easeOut(duration: 0.12), value: isHovering)
                VStack(spacing: 0) {
                    Text(utility.shortName).font(.system(size: 12)).foregroundStyle(isOn || isBlocked ? Palette.ink : Palette.muted)
                    // El hueco se reserva siempre: nada se mueve al encender algo.
                    Text(status ?? " ").lettering(.caption).foregroundStyle(Palette.soft).frame(height: 14)
                }
                .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(BareStyle()).onHover { isHovering = $0 }
        .contextMenu {
            if isBlocked { Button("Apagar") { utility.isOn = false } }
            if utility == .awake { AwakeDurations() }
            Button("Opciones…") { open(.tools, utility) }
            Divider()
            Button("Elegir las del menú…") { open(.tools) }
        }
        .help(!isBlocked ? name : utility == .clipboard ? String(localized: "Da permiso a Brisa en Ajustes del Sistema, en Pegar desde otras apps.") : String(localized: "Activa Brisa en Ajustes del Sistema, Accesibilidad"))
        .accessibilityLabel(name).accessibilityValue(status ?? (isOn ? String(localized: "Encendido") : String(localized: "Apagado")))
    }
}

/// Elegir cuánto también lo enciende.
private struct AwakeDurations: View {
    var body: some View {
        let utilities = Utilities.shared
        // Sin `labelsHidden`, que con el tema puesto deja en blanco también los nombres.
        Picker(selection: Binding { utilities.duration } set: {
            utilities.duration = $0
            if !utilities.isAwake { utilities.toggleAwake() }
        }) { ForEach(Utilities.Duration.allCases) { Text($0.title) } } label: { EmptyView() }
            .pickerStyle(.inline)
    }
}

/// Una vista por dato: cada segundo solo se redibuja el que cambia.
private struct Measures: View {
    var body: some View {
        HStack(spacing: 0) {
            MemoryLink()
            Spacer(minLength: 0)
            CPUMeasure()
            Spacer(minLength: 0)
            DiskMeasure()
        }
        .lettering(.caption).foregroundStyle(Palette.soft).lineLimit(1).frame(height: 28).padding(.horizontal, 4)
    }
}
/// Lleva a las apps, salvo que arriba ya haya un botón para eso.
private struct MemoryLink: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        if monitor.pressure.isTight { MemoryMeasure() } else {
            Button { MenuPanel.shared.showsApps = true } label: {
                HStack(spacing: 3) {
                    MemoryMeasure()
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).accessibilityHidden(true)
                }
                .frame(height: 28)
            }
            .buttonStyle(BareStyle()).help("Ver apps").accessibilityHint("Ver apps")
        }
    }
}
private func figure(_ text: String) -> Text { Text(text).fontWeight(.semibold).foregroundStyle(Palette.ink) }
private struct MemoryMeasure: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Text("Memoria \(figure(monitor.memory.fraction.asPercent))") }
}
private struct CPUMeasure: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Text("Procesador \(figure(monitor.cpu.asPercent))") }
}
private struct DiskMeasure: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { Text("\(figure(monitor.disk.free.asSize)) libres") }
}

// MARK: Piezas de las páginas

/// Volver y dónde se está. Esc también vuelve.
struct MenuPageBar<Trailing: View>: View {
    let title: String
    var isLocked = false
    let back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 2) {
            Button("Volver", systemImage: "chevron.left", action: back)
                .buttonStyle(IconStyle()).fontWeight(.semibold).keyboardShortcut(.cancelAction).help("Volver")
                .disabled(isLocked).opacity(isLocked ? 0.4 : 1).padding(.leading, -6)
            Text(title).lettering(.strong)
            Spacer(minLength: 0)
            trailing
        }
        .frame(height: 28)
    }
}
extension MenuPageBar where Trailing == EmptyView {
    init(title: String, back: @escaping () -> Void) { self.init(title: title, back: back) { EmptyView() } }
}

struct MenuHeading: View {
    let title: String
    let line: String
    var isCaution = false
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isCaution { CautionIcon(size: 15).frame(height: 21) }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).headline(.section)
                Text(line).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
