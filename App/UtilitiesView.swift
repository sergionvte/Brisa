import SwiftUI

struct UtilitiesView: View {
    @Environment(Utilities.self) private var utilities
    /// Se apagó al quitar su última opción: las opciones siguen a la vista para poder elegir otra.
    @State private var scrollLingers = false
    @State private var clickLingers = false

    var body: some View {
        @Bindable var utilities = utilities
        Page {
            PageHeader(title: String(localized: "Utilidades"))
        } content: {
            PermissionNotice()
            VStack(alignment: .leading, spacing: 24) {
                row(.coffee, String(localized: "Mantener despierto"), String(localized: "Tu Mac no se duerme solo."),
                    isOn: Binding { utilities.isAwake } set: { if $0 != utilities.isAwake { utilities.toggleAwake() } }) {
                    HStack(spacing: 12) {
                        Text("Durante").accessibilityHidden(true)
                        Segments(title: String(localized: "Durante"), options: Utilities.Duration.allCases, selection: $utilities.duration) { $0.title }
                        Spacer(minLength: 0)
                        Text(utilities.awakeStatus).monospacedDigit().foregroundStyle(Palette.muted)
                    }
                    Toggle("Dejar que se apague la pantalla", isOn: $utilities.allowsDisplaySleep)
                    note(String(localized: "Al cerrar la tapa se duerme igual."))
                }
                row(.scroll, String(localized: "Invertir el desplazamiento"), String(localized: "La rueda o el trackpad, al revés."),
                    isOn: utilities.master(\.reversesWheel, lingers: $scrollLingers), lingers: scrollLingers) {
                    ScrollOptions(lingers: $scrollLingers)
                    if utilities.reversesWheel { rivalNotice(.wheel) }
                }
                row(.middleClick, String(localized: "Clic central"), String(localized: "Abre enlaces en otra pestaña o cierra pestañas."),
                    isOn: utilities.master(\.middleClick, lingers: $clickLingers), lingers: clickLingers) {
                    Toggle("Con tres dedos en el trackpad", isOn: utilities.option(\.middleWithFingers, of: \.middleClick, lingers: $clickLingers))
                    if utilities.middleWithFingers { note(String(localized: "Puede coincidir con «Consultar» y «Arrastrar con tres dedos».")) }
                    Toggle("Con los dos botones del ratón a la vez", isOn: utilities.option(\.middleWithButtons, of: \.middleClick, lingers: $clickLingers))
                    if utilities.middleWithButtons { note(String(localized: "Al mantener pulsado un botón, el clic tarda 0,05 segundos más.")) }
                    if utilities.middleClick && utilities.middleWithFingers { rivalNotice(.middleClick) }
                }
                row(.gestures, String(localized: "Gestos con el ratón"), String(localized: "Pulsa los dos botones y mueve el ratón."), isOn: $utilities.mouseGestures) {
                    note(String(localized: "A los lados cambia de escritorio, uno por gesto. Arriba abre Mission Control. Abajo muestra las ventanas de la app."))
                    note(utilities.buttonsMakeMiddleClick ? String(localized: "Si no mueves el ratón, es un clic central.") : String(localized: "Si no mueves el ratón, no pasa nada."))
                }
                row(.edges, String(localized: "Bordes del trackpad"), utilities.edgesAreHorizontal ? String(localized: "Volumen arriba y brillo abajo.") : String(localized: "Volumen a la derecha y brillo a la izquierda."),
                    isOn: $utilities.trackpadEdges) {
                    Toggle("Usar los bordes de arriba y abajo", isOn: $utilities.edgesAreHorizontal).toggleStyle(.switch).controlSize(.small)
                    note(utilities.edgesAreHorizontal ? String(localized: "Desliza un dedo a la derecha o a la izquierda, justo por el borde. El puntero no se mueve mientras tanto.")
                        : String(localized: "Desliza un dedo arriba o abajo, justo por el borde. El puntero no se mueve mientras tanto."))
                }
                row(.windows, String(localized: "Cambiar de ventana"), String(localized: "Como Alt + Tab en Windows, con todas las ventanas a la vista."), isOn: $utilities.windowSwitcher) {
                    ShortcutField()
                    let held = utilities.switcherShortcut.modifierSymbols, key = utilities.switcherShortcut.keyName
                    note(String(localized: "Mantén \(held) y pulsa \(key) para avanzar; con Mayúsculas, hacia atrás. Al soltar \(held) vas a la ventana elegida."))
                    if utilities.switcherShortcut.replacesSystem { note(String(localized: "Sustituye al ⌘ Tab de macOS mientras está encendido.")) }
                    if utilities.switcherFailed { Notice(String(localized: "macOS no deja usar ese atajo. Elige otro.")) }
                    if !utilities.seesWindows {
                        Notice(String(localized: "Para ver miniaturas en lugar de iconos, activa Brisa en Grabación de pantalla y vuelve a abrirla."), action: String(localized: "Abrir Ajustes")) {
                            // Pedirlo es lo que pone a Brisa en la lista.
                            CGRequestScreenCaptureAccess()
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                        }
                    }
                }
            }
            .card()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            utilities.refreshPermission()
            utilities.refreshRivals()
        }
        .onAppear { utilities.refreshRivals() }
    }

    private func row(_ icon: BrisaIcon, _ title: String, _ text: String, isOn: Binding<Bool>, lingers: Bool = false,
                     @ViewBuilder options: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Glyph(icon: icon, fill: isOn.wrappedValue ? .on : .neutral)
                SettingRow(title, text) { Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch) }
            }
            if isOn.wrappedValue || lingers { VStack(alignment: .leading, spacing: 8) { options() }.padding(.leading, 44) }
        }
    }

    private func note(_ text: String) -> some View { Text(text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }

    @ViewBuilder private func rivalNotice(_ kind: Utilities.Kind) -> some View {
        if let name = utilities.rivals[kind]?.localizedName {
            Notice(String(localized: "\(name) está abierta y hace lo mismo. Usa solo una de las dos."), action: String(localized: "Cerrar \(name)")) { utilities.quitRival(kind) }
        }
    }
}

extension Utilities {
    /// Interruptor general: al apagarlo, sus opciones se pliegan al momento.
    func master(_ utility: ReferenceWritableKeyPath<Utilities, Bool>, lingers: Binding<Bool>) -> Binding<Bool> {
        Binding { self[keyPath: utility] } set: {
            lingers.wrappedValue = false
            self[keyPath: utility] = $0
        }
    }

    /// Opción de una utilidad: marcarla la enciende; quitar la última la apaga sin esconder las opciones.
    func option(_ option: ReferenceWritableKeyPath<Utilities, Bool>, of utility: ReferenceWritableKeyPath<Utilities, Bool>, lingers: Binding<Bool>) -> Binding<Bool> {
        Binding { self[keyPath: option] } set: { isOn in
            self[keyPath: option] = isOn
            if isOn && !self[keyPath: utility] { self[keyPath: utility] = true }
            lingers.wrappedValue = !self[keyPath: utility]
        }
    }
}

/// Se muestra en Utilidades y en Ajustes; es el mismo ajuste.
struct ScrollOptions: View {
    @Environment(Utilities.self) private var utilities
    @Binding var lingers: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Ratón", isOn: utilities.option(\.reversesMouse, of: \.reversesWheel, lingers: $lingers))
            Toggle("Trackpad y Magic Mouse", isOn: utilities.option(\.reversesTrackpad, of: \.reversesWheel, lingers: $lingers))
        }
    }
}

/// Falta el permiso de Accesibilidad, o macOS no ha dejado usarlo.
struct PermissionNotice: View {
    @Environment(Utilities.self) private var utilities
    var body: some View {
        if utilities.hasFailed || utilities.needsPermission {
            Notice(title: utilities.hasFailed ? String(localized: "macOS no ha dejado activarlo") : String(localized: "Falta un permiso de macOS"),
                   utilities.hasFailed ? String(localized: "Quita Brisa de la lista de Accesibilidad, vuelve a añadirla y ábrela de nuevo.")
                       : String(localized: "Activa Brisa en Accesibilidad para usar estas opciones. No lee lo que escribes."), action: String(localized: "Abrir Ajustes")) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
        }
    }
}

/// Los interruptores, a mano en la barra de menús.
struct QuickUtilities: View {
    @Environment(Utilities.self) private var utilities

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            tile(.coffee, String(localized: "Despierto"), utilities.isAwake, status: utilities.awakeUntil.map { String(localized: "Hasta \($0.formatted(date: .omitted, time: .shortened))") },
                 name: String(localized: "Mantener despierto")) { utilities.toggleAwake() }
            tile(.scroll, String(localized: "Invertir"), utilities.reversesWheel, needsPermission: true, name: String(localized: "Invertir el desplazamiento")) { utilities.reversesWheel.toggle() }
            tile(.middleClick, String(localized: "Clic central"), utilities.middleClick, needsPermission: true, name: String(localized: "Clic central")) { utilities.middleClick.toggle() }
            tile(.gestures, String(localized: "Gestos"), utilities.mouseGestures, needsPermission: true, name: String(localized: "Gestos con el ratón")) { utilities.mouseGestures.toggle() }
            tile(.edges, String(localized: "Bordes"), utilities.trackpadEdges, needsPermission: true, name: String(localized: "Bordes del trackpad")) { utilities.trackpadEdges.toggle() }
            tile(.windows, String(localized: "Ventanas"), utilities.windowSwitcher, needsPermission: true, name: String(localized: "Cambiar de ventana")) { utilities.windowSwitcher.toggle() }
        }
    }

    private func tile(_ icon: BrisaIcon, _ title: String, _ isOn: Bool, status: String? = nil, needsPermission: Bool = false, name: String,
                      action: @escaping () -> Void) -> some View {
        let isBlocked = isOn && needsPermission && (!utilities.isTrusted || utilities.hasFailed)
        let state = isBlocked ? String(localized: "Falta permiso") : isOn ? status ?? String(localized: "Encendido") : nil
        return Button(action: action) {
            VStack(spacing: 4) {
                Glyph(icon: icon, fill: isBlocked ? .caution : isOn ? .on : .neutral)
                VStack(spacing: 0) {
                    Text(title).lettering(.caption).fontWeight(isOn ? .semibold : .regular)
                    // El hueco se reserva siempre: el panel no cambia de alto al encender algo.
                    Text(state ?? " ").lettering(.caption).foregroundStyle(isBlocked ? Palette.ink : Palette.soft)
                }
                .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(BareStyle())
        .help(isBlocked ? String(localized: "Activa Brisa en Ajustes del Sistema, Accesibilidad") : name)
        .accessibilityLabel(name).accessibilityValue(state ?? String(localized: "Apagado"))
    }
}
