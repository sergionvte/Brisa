import SwiftUI

/// Siempre está presente, así que también se encarga de abrir la ventana al arrancar.
struct MenuBarIcon: View {
    @Environment(Monitor.self) private var monitor
    @Environment(Utilities.self) private var utilities
    @Environment(\.openWindow) private var openWindow

    /// Solo una memoria al límite tapa la taza: si no, parecería que ya no se mantiene despierto.
    private var symbol: String {
        if utilities.isAwake && monitor.pressure != .critical { return "cup.and.saucer.fill" }
        return monitor.pressure == .normal ? "wind" : monitor.pressure.symbol
    }

    var body: some View {
        Image(systemName: symbol)
            .accessibilityLabel("Brisa. " + monitor.pressure.headline + (utilities.isAwake ? ". " + String(localized: "Manteniendo el Mac despierto") : ""))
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
/// porque macOS da un salto al cambiarlo de alto. Mide cada segundo mientras está abierto; el ritmo lo marca `Monitor`.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    private let panel = MenuPanel.shared, store = OrganizerStore.shared

    var body: some View {
        Group {
            if let quick = store.quick { MenuOrganizePage(quick: quick) } else if panel.showsApps { MenuMemoryPage() } else { MenuHomePage() }
        }
        .padding(12).frame(width: 340, height: 524, alignment: .top)
        .background { Backdrop(theme: theme) }
        .background { PanelProbe() }
        .task { if !model.hasScanned { await model.scan() } }
    }
}

/// Abre la ventana en una sección y cierra el panel.
struct OpenInBrisa {
    let dismiss: DismissAction
    @MainActor func callAsFunction(_ section: AppSection?) {
        AppDelegate.open(section)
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
                    CleanRow().padding(.top, 4)
                }
                VStack(spacing: 8) {
                    Button { open(.tools) } label: {
                        HStack(spacing: 4) {
                            Text("Utilidades").lettering(.strong)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.soft).accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(BareStyle()).help("Se abre en Brisa").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4)
                    UtilityGrid()
                }
            }
            Spacer(minLength: 0)
            Measures().padding(.bottom, 4)
            Button { open(nil) } label: { Text("Abrir Brisa").frame(maxWidth: .infinity) }.buttonStyle(.pill).controlSize(.large)
        }
    }
}

private struct Status: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.openInBrisa) private var open

    var body: some View {
        // El título tiene el ancho entero: «La memoria está al límite» no cabe junto al botón.
        PressureHeading(pressure: monitor.pressure)
            .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                if monitor.pressure != .normal { Button("Ver apps") { MenuPanel.shared.showsApps = true }.buttonStyle(.pill) }
            }
            .overlay(alignment: .topTrailing) {
                Menu("Más opciones", systemImage: "ellipsis") {
                    Button("Ajustes…") { open(.settings) }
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
        let isTight = pressure != .normal
        MenuHeading(title: pressure.headline, line: isTight ? String(localized: "Cierra lo que no uses.") : String(localized: "No hace falta cerrar nada."), isCaution: isTight)
    }
}

private struct FolderPicker: View {
    private let store = OrganizerStore.shared

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("Ordenar una carpeta").lettering(.strong).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(store.isWorking ? String(localized: "Brisa ya está ordenando.") : String(localized: "Verás los cambios antes"))
                    .lettering(.caption).foregroundStyle(Palette.soft).lineLimit(1)
            }
            .padding(.horizontal, 4)
            HStack(spacing: 8) {
                ForEach(KnownFolder.quick) { folder in
                    Button { Task { await store.prepare(folder) } } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            IconView(icon: folder.icon, size: 22)
                            Text(folder.name)
                        }
                    }
                    .buttonStyle(FolderButtonStyle())
                    .help("Ordenar \(folder.name)").accessibilityLabel("Ordenar \(folder.name)")
                }
            }
            .disabled(store.isWorking)
        }
    }
}

/// La fila se queda aunque no haya nada: así el resto no se mueve de sitio.
private struct CleanRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openInBrisa) private var open

    var body: some View {
        let isWorthIt = model.isWorthCleaning
        let (title, line) = if isWorthIt { (String(localized: "Limpiar \(model.suggestedBytes.asSize)"), String(localized: "Cachés y archivos que sobran")) }
            else if model.hasScanned { (String(localized: "Poco que limpiar"), String(localized: "Tu Mac está al día")) }
            else { (String(localized: "Mirando tu Mac…"), String(localized: "Solo mira, no toca nada.")) }
        HStack(spacing: 10) {
            Glyph(icon: .clean, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lettering(.strong)
                Text(line).lettering(.caption).foregroundStyle(Palette.muted)
            }
            .lineLimit(1).accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if isWorthIt {
                Button("Revisar") {
                    UserDefaults.standard.set(CleanTab.system.rawValue, forKey: "cleanTab")
                    open(.clean)
                }
                .buttonStyle(.pill).fixedSize().help("Se abre en Brisa").accessibilityLabel("Revisar \(model.suggestedBytes.asSize)")
            }
        }
        .frame(height: 32).card(padding: 10)
    }
}

/// Los interruptores, tres por fila: caben hasta nueve antes de tener que elegir cuáles salen.
private struct UtilityGrid: View {
    @Environment(Utilities.self) private var utilities

    var body: some View {
        @Bindable var utilities = utilities
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                UtilityCell(icon: .coffee, title: String(localized: "Despierto"), name: String(localized: "Mantener despierto"),
                            isOn: Binding { utilities.isAwake } set: { if $0 != utilities.isAwake { utilities.toggleAwake() } },
                            status: utilities.awakeUntil.map { String(localized: "Hasta \($0.formatted(date: .omitted, time: .shortened))") }, needsPermission: false)
                UtilityCell(icon: .scroll, title: String(localized: "Invertir"), name: String(localized: "Invertir el desplazamiento"), isOn: $utilities.reversesWheel)
                UtilityCell(icon: .middleClick, title: String(localized: "Clic central"), name: String(localized: "Clic central"), isOn: $utilities.middleClick)
            }
            GridRow {
                UtilityCell(icon: .gestures, title: String(localized: "Gestos"), name: String(localized: "Gestos con el ratón"), isOn: $utilities.mouseGestures)
                UtilityCell(icon: .edges, title: String(localized: "Bordes"), name: String(localized: "Bordes del trackpad"), isOn: $utilities.trackpadEdges)
                UtilityCell(icon: .windows, title: String(localized: "Ventanas"), name: String(localized: "Cambiar de ventana"), isOn: $utilities.windowSwitcher)
            }
        }
    }
}

private struct UtilityCell: View {
    @Environment(Utilities.self) private var utilities
    @Environment(\.openInBrisa) private var open
    let icon: BrisaIcon
    let title: String
    let name: String
    @Binding var isOn: Bool
    var status: String?
    var needsPermission = true
    @State private var isHovering = false

    var body: some View {
        let isBlocked = isOn && needsPermission && (!utilities.isTrusted || utilities.hasFailed)
        let status = isBlocked ? String(localized: "Falta permiso") : isOn ? status : nil
        Button {
            // Sin permiso no hace nada: pulsar lleva a darlo, no a apagarla.
            if isBlocked { openPrivacySettings("Privacy_Accessibility") } else { isOn.toggle() }
        } label: {
            VStack(spacing: 5) {
                Glyph(icon: icon, size: 36, fill: isBlocked ? .caution : isOn ? .on : .neutral, hasRing: true)
                    .environment(\.isOnCard, isHovering)
                    .opacity(isHovering && isOn ? 0.88 : 1)
                VStack(spacing: 0) {
                    Text(title).font(.system(size: 12, weight: isOn ? .semibold : .regular))
                    // El hueco se reserva siempre: nada se mueve al encender algo.
                    Text(status ?? " ").lettering(.caption).foregroundStyle(Palette.soft)
                }
                .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(BareStyle()).onHover { isHovering = $0 }
        .contextMenu {
            if isBlocked { Button("Apagar") { isOn = false } }
            Button("Opciones…") { open(.tools) }
        }
        .help(isBlocked ? String(localized: "Activa Brisa en Ajustes del Sistema, Accesibilidad") : name)
        .accessibilityLabel(name).accessibilityValue(status ?? (isOn ? String(localized: "Encendido") : String(localized: "Apagado")))
    }
}

/// Una vista por dato: cada segundo solo se redibuja el que cambia.
private struct Measures: View {
    @Environment(\.openInBrisa) private var open

    var body: some View {
        HStack(spacing: 0) {
            Button { MenuPanel.shared.showsApps = true } label: {
                HStack(spacing: 3) {
                    MemoryMeasure()
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.soft).accessibilityHidden(true)
                }
                .frame(height: 28)
            }
            .help("Ver apps").accessibilityHint("Ver apps")
            Spacer(minLength: 0)
            Button { open(.home) } label: { CPUMeasure().frame(height: 28) }.help("Se abre en Brisa")
            Spacer(minLength: 0)
            Button { open(.home) } label: { DiskMeasure().frame(height: 28) }.help("Se abre en Brisa")
        }
        .buttonStyle(BareStyle()).lettering(.caption).foregroundStyle(Palette.soft).lineLimit(1).padding(.horizontal, 4)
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
    var icon: BrisaIcon?
    var isLocked = false
    let back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 2) {
            Button("Volver", systemImage: "chevron.left", action: back)
                .buttonStyle(IconStyle()).fontWeight(.semibold).keyboardShortcut(.cancelAction).help("Volver")
                .disabled(isLocked).opacity(isLocked ? 0.4 : 1).padding(.leading, -6)
            HStack(spacing: 7) {
                if let icon { IconView(icon: icon, size: 16) }
                Text(title).lettering(.strong)
            }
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

extension View {
    /// Tarjeta con una lista que se desplaza por dentro.
    func menuListCard() -> some View { modifier(MenuListCard()) }
}
private struct MenuListCard: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        content.environment(\.isOnCard, true).background(theme.card).clipShape(shape).contrastBorder(shape)
    }
}
