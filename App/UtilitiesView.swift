import SwiftUI

struct UtilitiesView: View {
    @Environment(Utilities.self) private var utilities
    @Environment(\.theme) private var theme

    var body: some View {
        @Bindable var utilities = utilities
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Utilidades", subtitle: "Pequeñas mejoras para el día a día. Apagadas no gastan nada.", icon: .tools, color: theme.accent)
                if utilities.needsPermission || utilities.hasFailed { permissionCard }
                card(.coffee, theme.rings[0], "Mantener despierto",
                     "Tu Mac no se dormirá solo: útil para descargas, presentaciones o vídeos. Al cerrar la tapa se duerme igual.",
                     isOn: Binding { utilities.isAwake } set: { if $0 != utilities.isAwake { utilities.toggleAwake() } }) {
                    HStack(spacing: 16) {
                        Picker("Durante", selection: $utilities.duration) {
                            ForEach(Utilities.Duration.allCases) { Text($0.title) }
                        }
                        .pickerStyle(.segmented).fixedSize()
                        Spacer(minLength: 0)
                        if utilities.isAwake { Text(utilities.awakeStatus).foregroundStyle(.secondary).monospacedDigit() }
                    }
                    Toggle("Dejar que se apague la pantalla", isOn: $utilities.allowsDisplaySleep)
                }
                card(.scroll, theme.rings[1], "Invertir el desplazamiento",
                     "Elige por separado si cambia el ratón, el trackpad o los dos.",
                     isOn: $utilities.reversesWheel) {
                    ScrollOptions()
                    if utilities.reversesWheel { rivalNote(.wheel) }
                }
                card(.middleClick, theme.rings[2], "Clic central",
                     "Abre enlaces en otra pestaña o cierra pestañas sin tener botón central.",
                     isOn: $utilities.middleClick) {
                    Group {
                        Toggle(isOn: $utilities.middleWithFingers) {
                            Text("Con tres dedos en el trackpad")
                            Text("Tocando o pulsando. Coincide con «Consultar» y «Arrastrar con tres dedos», si los usas.")
                        }
                        Toggle(isOn: $utilities.middleWithButtons) {
                            Text("Con los botones izquierdo y derecho del ratón a la vez")
                            Text("Como en Linux. Al mantener pulsado un botón del ratón, el clic tarda 0,05 segundos más. El trackpad no cambia.")
                        }
                    }
                    .disabled(!utilities.middleClick)
                    if utilities.middleClick && utilities.middleWithFingers { rivalNote(.middleClick) }
                }
                card(.gestures, theme.rings[0], "Gestos con el ratón",
                     "Pulsa a la vez los botones izquierdo y derecho y mueve el ratón, como si deslizaras tres dedos en el trackpad.",
                     isOn: $utilities.mouseGestures) {
                    Group {
                        Text("A los lados cambia de escritorio, uno por gesto; hacia arriba abre Mission Control y hacia abajo muestra las ventanas de la app.")
                        Text(utilities.buttonsMakeMiddleClick ? "Si no lo mueves, es un clic central, como has elegido arriba."
                             : "Si no lo mueves, no pasa nada. Para que sea un clic central, marca esa opción en «Clic central».")
                    }
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 24)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            utilities.refreshPermission()
            utilities.refreshRivals()
        }
        .onAppear { utilities.refreshRivals() }
    }

    @ViewBuilder private func rivalNote(_ kind: Utilities.Kind) -> some View {
        if let name = utilities.rivals[kind]?.localizedName {
            HStack(spacing: 12) {
                Label { Text("\(name) está abierta y hace lo mismo. Usa solo una de las dos.") } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                .font(.callout)
                Spacer(minLength: 0)
                Button("Cerrar \(name)") { utilities.quitRival(kind) }.buttonStyle(.glass)
            }
        }
    }

    private var permissionCard: some View {
        HStack(spacing: 14) {
            Glyph(icon: .shield, color: .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(utilities.hasFailed ? "macOS no ha dejado activarlo" : "Falta un permiso").font(.headline)
                Text(utilities.hasFailed ? "Quita Brisa de la lista de Accesibilidad, vuelve a añadirla y ábrela de nuevo."
                     : "Para cambiar la rueda o los clics, macOS pide activar Brisa en Accesibilidad. No lee lo que escribes.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Abrir Ajustes") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            .buttonStyle(.glassProminent)
        }
        .card()
    }

    private func card(_ icon: BrisaIcon, _ color: Color, _ title: String, _ text: String, isOn: Binding<Bool>,
                      @ViewBuilder options: () -> some View = { EmptyView() }) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Glyph(icon: icon, color: color, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.large)
            }
            VStack(alignment: .leading, spacing: 10) { options().padding(.top, 2) }.padding(.leading, 58).padding(.top, 10)
        }
        .card()
    }
}

/// Se muestra en Utilidades y en Ajustes; es el mismo ajuste.
struct ScrollOptions: View {
    @Environment(Utilities.self) private var utilities
    var body: some View {
        @Bindable var utilities = utilities
        Group {
            Toggle(isOn: $utilities.reversesMouse) {
                Text("Ratón")
                Text("La rueda gira al revés de como está en Ajustes del Sistema.")
            }
            Toggle(isOn: $utilities.reversesTrackpad) {
                Text("Trackpad")
                Text("También el Magic Mouse, que se desliza igual.")
            }
        }
        .disabled(!utilities.reversesWheel)
    }
}

/// Los interruptores, a mano en la barra de menús.
struct QuickUtilities: View {
    @Environment(Utilities.self) private var utilities
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            tile(.coffee, "Despierto", utilities.isAwake, status: utilities.awakeUntil.map { "Hasta \($0.formatted(date: .omitted, time: .shortened))" }, help: "Mantener despierto: \(utilities.awakeStatus.lowercased())") { utilities.toggleAwake() }
            tile(.scroll, "Invertir", utilities.reversesWheel, needsPermission: true, help: "Invertir el desplazamiento") { utilities.reversesWheel.toggle() }
            tile(.middleClick, "Clic central", utilities.middleClick, needsPermission: true, help: "Clic central") { utilities.middleClick.toggle() }
            tile(.gestures, "Gestos", utilities.mouseGestures, needsPermission: true, help: "Gestos con el ratón") { utilities.mouseGestures.toggle() }
        }
    }

    private func tile(_ icon: BrisaIcon, _ title: String, _ isOn: Bool, status: String? = nil, needsPermission: Bool = false, help: String, action: @escaping () -> Void) -> some View {
        let isBlocked = isOn && needsPermission && (!utilities.isTrusted || utilities.hasFailed)
        return Button(action: action) {
            VStack(spacing: 5) {
                IconView(icon: icon, size: 22)
                VStack(spacing: 1) {
                    Text(title).font(.caption.weight(.medium))
                    Text(isBlocked ? "Falta permiso" : isOn ? status ?? "Encendido" : "Apagado").font(.caption2).opacity(0.75).monospacedDigit()
                }
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(isOn && !isBlocked ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(isOn && !isBlocked ? theme.accent.mix(with: .black, by: 0.18) : .clear, in: .rect(cornerRadius: 16, style: .continuous))
            .panel(radius: 16)
        }
        .buttonStyle(LiftStyle())
        .help(isBlocked ? "Activa Brisa en Ajustes del Sistema, Accesibilidad" : help)
        .accessibilityLabel(help).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
