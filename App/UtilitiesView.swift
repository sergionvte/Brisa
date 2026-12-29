import SwiftUI

/// Todas a la vista, con su interruptor. Lo que se puede ajustar en cada una está en su pantalla.
struct UtilitiesView: View {
    var body: some View {
        let count = Utility.allCases.count(where: \.isOn)
        Page(spacing: 20) {
            PageHeader(title: String(localized: "Utilidades"),
                       line: count == 0 ? String(localized: "Ninguna encendida") : counted(count, String(localized: "encendida"), String(localized: "encendidas")))
        } content: {
            PermissionNotice()
            VStack(spacing: 0) {
                ForEach(Utility.allCases) { utility in
                    UtilityRow(utility: utility)
                    if utility.isOn { UtilityWarnings(utility: utility).inRow(leading: 56) }
                }
            }
            .rowsCard()
        }
        .refreshesUtilities()
    }
}

/// La pantalla de una utilidad: su interruptor, sus avisos y sus opciones.
struct UtilityView: View {
    @Environment(Utilities.self) private var utilities
    let utility: Utility

    var body: some View {
        let isOn = utility.isOn, isBlocked = utility.isBlocked
        Page(spacing: 20) {
            PageHeader(title: utility.name, line: utility.text)
        } content: {
            if isBlocked { PermissionNotice() }
            HStack(spacing: 12) {
                Glyph(icon: utility.icon, size: 36, fill: isBlocked ? .caution : isOn ? .on : .neutral)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isOn ? String(localized: "Encendido") : String(localized: "Apagado")).lettering(.strong)
                    if let status = isBlocked ? String(localized: "Falta permiso") : utility.status { Text(status).monospacedDigit().foregroundStyle(Palette.muted) }
                }
                .accessibilityHidden(true)
                Spacer(minLength: 0)
                Toggle(utility.name, isOn: Binding { isOn } set: { utility.isOn = $0 }).labelsHidden().toggleStyle(.switch)
            }
            .frame(minHeight: 36).card()
            if isOn { UtilityWarnings(utility: utility) }
            VStack(alignment: .leading, spacing: 12) { UtilityOptions(utility: utility) }.card()
        }
        .refreshesUtilities()
    }
}

private extension View {
    /// Los permisos y las otras apps pueden cambiar mientras Brisa no está delante.
    func refreshesUtilities() -> some View {
        onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Utilities.shared.refreshPermission()
            Utilities.shared.refreshRivals()
            MenuBarIcons.shared.refresh()
        }
        .onAppear {
            Utilities.shared.refreshRivals()
            MenuBarIcons.shared.refresh()
        }
    }
}

private extension Utility {
    var text: String {
        switch self {
        case .awake: String(localized: "Tu Mac no se duerme solo.")
        case .scroll: String(localized: "La rueda o el trackpad, al revés.")
        case .middleClick: String(localized: "Abre enlaces en otra pestaña o cierra pestañas.")
        case .gestures: String(localized: "Pulsa los dos botones y mueve el ratón.")
        case .edges: String(localized: "Desliza por un borde o toca dos veces una esquina.")
        case .windows: String(localized: "Como Alt + Tab en Windows, con todas las ventanas a la vista.")
        case .notes: Utilities.shared.notesOnLeft ? String(localized: "Acerca el puntero al borde izquierdo de la pantalla.")
            : String(localized: "Acerca el puntero al borde derecho de la pantalla.")
        case .menuBar: String(localized: "Guarda los que no miras y sácalos con un clic.")
        case .keyboard: String(localized: "Para limpiarlo sin escribir nada. El ratón sigue funcionando.")
        }
    }

    var status: String? {
        let utilities = Utilities.shared
        return switch self {
        case .awake: utilities.awakeStatus
        case .scroll where isOn:
            utilities.reversesMouse && utilities.reversesTrackpad ? String(localized: "Ratón y trackpad") : utilities.reversesMouse ? String(localized: "Ratón") : String(localized: "Trackpad")
        case .windows: utilities.switcherShortcut.title
        case .menuBar where isOn && MenuBarIcons.shared.count > 0:
            counted(MenuBarIcons.shared.count, String(localized: "escondido"), String(localized: "escondidos"))
        case .keyboard where isOn: String(localized: "Bloqueado")
        default: nil
        }
    }
}

private struct UtilityWarnings: View {
    @Environment(Utilities.self) private var utilities
    private let store = NotesStore.shared
    let utility: Utility

    var body: some View {
        switch utility {
        case .scroll: rivalNotice(.wheel)
        case .middleClick: if utilities.middleWithFingers { rivalNotice(.middleClick) }
        case .windows:
            if utilities.switcherFailed { Notice(String(localized: "macOS no deja usar ese atajo. Elige otro.")) }
            picturesNotice
        case .edges: if utilities.edgeActions.slides.contains(.windows) { picturesNotice }
        case .notes:
            if store.isSyncing, case .failed(let failure) = store.status {
                switch failure {
                case .notAllowed:
                    Notice(String(localized: "Para sincronizar, activa Notas dentro de Brisa en Automatización."), action: String(localized: "Abrir Ajustes")) { openPrivacySettings("Privacy_Automation") }
                case .noFolder: Notice(String(localized: "La carpeta ya no está en Notas. Elige otra."))
                case .noAnswer: Notice(String(localized: "Notas no ha respondido. Lo que escribas sigue guardado en este Mac."), action: String(localized: "Reintentar")) { store.sync() }
                }
            }
        case .menuBar:
            switch MenuBarIcons.shared.problem {
            case .noAccess: Notice(String(localized: "Brisa ya no puede usar la carpeta de macOS con los iconos de la barra."), action: String(localized: "Dar acceso…")) { MenuBarIcons.shared.retry() }
            case .failed: Notice(String(localized: "macOS no ha dejado cambiar los iconos. También puedes hacerlo en Ajustes del Sistema → Barra de menús."), action: String(localized: "Reintentar")) { MenuBarIcons.shared.retry() }
            case nil: EmptyView()
            }
        case .keyboard:
            if utilities.keyboardGetsThrough { Notice(String(localized: "Una app abierta protege lo que escribes en ella, y ahí las teclas siguen funcionando. Haz clic en otra ventana antes de limpiar.")) }
        case .awake, .gestures: EmptyView()
        }
    }

    /// Las miniaturas necesitan otro permiso.
    @ViewBuilder private var picturesNotice: some View {
        if !utilities.seesWindows {
            Notice(String(localized: "Para ver miniaturas en lugar de iconos, activa Brisa en Grabación de pantalla y vuelve a abrirla."), action: String(localized: "Abrir Ajustes")) {
                // Pedirlo es lo que pone a Brisa en la lista.
                CGRequestScreenCaptureAccess()
                openPrivacySettings("Privacy_ScreenCapture")
            }
        }
    }

    @ViewBuilder private func rivalNotice(_ kind: Utilities.Kind) -> some View {
        if let name = utilities.rivals[kind]?.localizedName {
            Notice(String(localized: "\(name) está abierta y hace lo mismo. Usa solo una de las dos."), action: String(localized: "Cerrar \(name)")) { utilities.quitRival(kind) }
        }
    }
}

private struct UtilityOptions: View {
    @Environment(Utilities.self) private var utilities
    private let store = NotesStore.shared
    let utility: Utility

    var body: some View {
        @Bindable var utilities = utilities
        @Bindable var store = store
        switch utility {
        case .awake:
            HStack(spacing: 12) {
                Text("Durante").accessibilityHidden(true)
                Segments(title: String(localized: "Durante"), options: Utilities.Duration.allCases, selection: $utilities.duration) { $0.title }
            }
            Toggle("Dejar que se apague la pantalla", isOn: $utilities.allowsDisplaySleep)
            note(String(localized: "Al cerrar la tapa se duerme igual."))
        case .scroll:
            Toggle("Ratón", isOn: utilities.option(\.reversesMouse, of: \.reversesWheel))
            Toggle("Trackpad y Magic Mouse", isOn: utilities.option(\.reversesTrackpad, of: \.reversesWheel))
        case .middleClick:
            Toggle("Con tres dedos en el trackpad", isOn: utilities.option(\.middleWithFingers, of: \.middleClick))
            if utilities.middleWithFingers { note(String(localized: "Puede coincidir con «Consultar» y «Arrastrar con tres dedos».")) }
            Toggle("Con los dos botones del ratón a la vez", isOn: utilities.option(\.middleWithButtons, of: \.middleClick))
            if utilities.middleWithButtons { note(String(localized: "Al mantener pulsado un botón, el clic tarda 0,05 segundos más.")) }
        case .gestures:
            note(String(localized: "A los lados cambia de escritorio, uno por gesto. Arriba abre Mission Control. Abajo muestra las ventanas de la app."))
            note(utilities.buttonsMakeMiddleClick ? String(localized: "Si no mueves el ratón, es un clic central.") : String(localized: "Si no mueves el ratón, no pasa nada."))
        case .edges:
            TrackpadMap(actions: Binding { utilities.edgeActions } set: {
                utilities.edgeActions = $0
                if !$0.isEmpty && !utilities.trackpadEdges { utilities.trackpadEdges = true }
            })
            HStack(spacing: 12) {
                Text("Sensibilidad").accessibilityHidden(true)
                Segments(title: String(localized: "Sensibilidad"), options: EdgeActions.Speed.allCases, selection: $utilities.edgeActions.speed, name: \.name)
            }
            Toggle("Vibrar un poco a cada paso", isOn: $utilities.edgesVibrate)
            note(String(localized: "Desliza justo por el borde. El puntero no se mueve mientras tanto."))
            let edges = utilities.edgeActions.slides
            if !edges.isDisjoint(with: [.volume, .brightness]) { note(String(localized: "Mantén ⌥ para afinar el volumen y el brillo.")) }
            if edges.contains(.undo) { note(String(localized: "Hacia la izquierda o hacia abajo deshace; al revés, rehace.")) }
            if edges.contains(.cursor) { note(String(localized: "El cursor va letra a letra en los bordes de arriba y abajo, y línea a línea en los laterales.")) }
            if edges.contains(.keyboardLight) { note(String(localized: "Con mucha luz en la habitación, macOS apaga la del teclado y no deja cambiarla.")) }
            if edges.contains(.seek) { note(String(localized: "Adelantar va de 5 en 5 segundos y mueve lo que salga en «Ahora suena». Con Música o Spotify, macOS puede pedir permiso la primera vez. Otras apps pueden no permitirlo.")) }
            if edges.contains(.windows) { note(String(localized: "Al deslizar recorres las ventanas; al levantar el dedo vas a la elegida.")) }
            if !utilities.edgeNotes && !utilities.edgeActions.taps.union(utilities.edgeActions.flicks.values).isDisjoint(with: [.notes]) { note(String(localized: "Para ver las notas, enciende también Notas.")) }
            if !utilities.edgeActions.taps.isEmpty { note(String(localized: "Los toques en una esquina en uso no hacen clic. Si aprietas, sí.")) }
        case .windows:
            ShortcutField()
            let held = utilities.switcherShortcut.modifierSymbols, key = utilities.switcherShortcut.keyName
            note(String(localized: "Mantén \(held) y pulsa \(key) para avanzar; con Mayúsculas, hacia atrás. Al soltar \(held) vas a la ventana elegida."))
            if utilities.switcherShortcut.replacesSystem { note(String(localized: "Sustituye al ⌘ Tab de macOS mientras está encendido.")) }
        case .notes:
            HStack(spacing: 12) {
                Text("Lado de la pantalla").accessibilityHidden(true)
                Segments(title: String(localized: "Lado de la pantalla"), options: [true, false], selection: $utilities.notesOnLeft) { $0 ? String(localized: "Izquierdo") : String(localized: "Derecho") }
            }
            note(String(localized: "Para cambiar el orden, arrastra una pestaña hacia arriba o hacia abajo."))
            Toggle("Ocultarlas cuando haya una app a pantalla completa", isOn: $utilities.notesHideInFullScreen)
            Toggle("Verlas también en el iPhone, con la app Notas", isOn: $store.isSyncing)
            if store.isSyncing {
                HStack(spacing: 12) {
                    Text("Carpeta de Notas").accessibilityHidden(true)
                    FolderMenu(name: store.folder?.name ?? "Brisa") {
                        if !store.folders.contains(where: { $0.name == "Brisa" }) { Button("Brisa") { store.choose(nil) } }
                        ForEach(store.folders, id: \.self) { folder in Button(folder.name) { store.choose(folder) } }
                    }
                }
                .task { await store.loadFolders() }
                note(String(localized: "Brisa solo lee esa carpeta: sus 30 notas más recientes. No hace falta tener Notas abierta: Brisa la abre escondida un momento y la cierra. macOS pide permiso la primera vez."))
            } else { note(String(localized: "Ahora se guardan solo en este Mac.")) }
        case .menuBar: MenuBarOptions()
        case .keyboard:
            note(String(localized: "Para desbloquearlo, apaga este interruptor o pulsa «Teclado» en el panel de la barra de menús."))
            note(String(localized: "También se desbloquea solo al bloquear la pantalla, al dormirse el Mac y al salir de Brisa."))
            note(String(localized: "El botón de encendido y Touch ID siguen funcionando: no los mantengas pulsados."))
        }
    }

    private func note(_ text: String) -> some View { Text(text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
}

/// Qué apps se esconden y cuánto tardan en volver a esconderse.
private struct MenuBarOptions: View {
    private let icons = MenuBarIcons.shared

    var body: some View {
        @Bindable var icons = icons
        if icons.isOn {
            if icons.apps.isEmpty { note(String(localized: "Ninguna app tiene iconos en la barra ahora mismo.")) } else {
                Text("Elige cuáles se esconden").lettering(.strong)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(icons.apps) { app in
                        Toggle(isOn: Binding { icons.chosen.contains(app.id) } set: { _ in icons.toggle(app.id) }) {
                            HStack(spacing: 10) {
                                if let path = app.path { Image(nsImage: Icons.icon(for: path)).resizable().frame(width: 20, height: 20).accessibilityHidden(true) }
                                Text(app.name).lineLimit(1).truncationMode(.middle)
                                if !app.isOpen { Text("Cerrada").foregroundStyle(Palette.muted) }
                            }
                        }
                    }
                }
            }
            Text("Iconos de Apple").lettering(.strong)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(SystemIcon.allCases, id: \.self) { icon in
                    Toggle(isOn: Binding { icons.chosenSystem.contains(icon) } set: { _ in icons.toggle(icon) }) {
                        HStack(spacing: 10) {
                            Image(systemName: icon.symbol).foregroundStyle(Palette.muted).frame(width: 20, height: 20).accessibilityHidden(true)
                            Text(icon.name)
                        }
                    }
                }
            }
            note(String(localized: "También puedes marcar los que ya tengas quitados: saldrán solo con la flecha."))
            Text("Aviso de privacidad").lettering(.strong)
            Toggle(isOn: Binding { icons.hidesNotice } set: { _ in icons.toggleNotice() }) {
                HStack(spacing: 10) {
                    Image(systemName: "square.3.layers.3d.top.filled").foregroundStyle(Palette.muted).frame(width: 20, height: 20).accessibilityHidden(true)
                    Text("Aviso de que una app controla a otras")
                }
            }
            note(String(localized: "Piénsalo antes: con él escondido no verás cuándo una app controla a otras, aunque no la esperes. macOS lo vuelve a poner a veces, y Brisa tarda hasta medio minuto en quitarlo. Una actualización puede impedirlo."))
            HStack(spacing: 12) {
                Text("Volver a esconderlos").accessibilityHidden(true)
                Segments(title: String(localized: "Volver a esconderlos"), options: MenuBarIcons.Delay.allCases, selection: $icons.delay) { $0.title }
            }
            note(String(localized: "La flecha ‹ de la barra los saca y los guarda. Para cambiarla de sitio, arrástrala con ⌘."))
        } else { note(String(localized: "Al encenderla, macOS te enseñará una carpeta: pulsa «Permitir». Solo lo pregunta la primera vez.")) }
        note(String(localized: "El reloj, el Centro de control y los avisos de cámara y micrófono no se pueden esconder."))
        note(String(localized: "Al apagar esta opción o salir de Brisa, todo vuelve a como estaba."))
    }

    private func note(_ text: String) -> some View { Text(text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
}

private extension SystemIcon {
    var name: String {
        switch self {
        case .wifi: String(localized: "Wifi")
        case .battery: String(localized: "Batería")
        case .sound: String(localized: "Sonido")
        case .bluetooth: "Bluetooth"
        case .airDrop: "AirDrop"
        case .focus: String(localized: "Modos de concentración")
        case .mirroring: String(localized: "Duplicación de pantalla")
        case .display: String(localized: "Pantalla")
        case .nowPlaying: String(localized: "Ahora suena")
        }
    }
    var symbol: String {
        switch self {
        case .wifi: "wifi"
        case .battery: "battery.100percent"
        case .sound: "speaker.wave.2"
        case .bluetooth: "dot.radiowaves.left.and.right"
        case .airDrop: "dot.radiowaves.up.forward"
        case .focus: "moon"
        case .mirroring: "rectangle.on.rectangle"
        case .display: "sun.max"
        case .nowPlaying: "play.circle"
        }
    }
}

/// El interruptor y la flecha son dos controles; con el ratón, el resto de la fila también lleva a su pantalla.
private struct UtilityRow: View {
    let utility: Utility

    var body: some View {
        let isBlocked = utility.isBlocked, isOn = utility.isOn, name = utility.name
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Glyph(icon: utility.icon, size: 36, fill: isBlocked ? .caution : isOn ? .on : .neutral)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).lettering(.strong)
                    Text(utility.text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if let status = isBlocked ? String(localized: "Falta permiso") : utility.status {
                    Text(status).monospacedDigit().foregroundStyle(isBlocked ? Palette.ink : Palette.muted).lineLimit(1).fixedSize()
                }
            }
            .frame(minHeight: 60).contentShape(.rect).onTapGesture(perform: open).accessibilityElement(children: .combine)
            Toggle(name, isOn: Binding { isOn } set: { utility.isOn = $0 }).labelsHidden().toggleStyle(.switch)
            Button(action: open) {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 16, height: 28)
            }
            .buttonStyle(BareStyle()).accessibilityLabel("Opciones de \(name)")
        }
        .row(minHeight: 60)
    }

    private func open() { Place(.tools, utility).save() }
}

private extension Utilities {
    /// Opción de una utilidad: marcarla la enciende; quitar la última la apaga.
    func option(_ option: ReferenceWritableKeyPath<Utilities, Bool>, of utility: ReferenceWritableKeyPath<Utilities, Bool>) -> Binding<Bool> {
        Binding { self[keyPath: option] } set: { isOn in
            self[keyPath: option] = isOn
            if isOn && !self[keyPath: utility] { self[keyPath: utility] = true }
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
                openPrivacySettings("Privacy_Accessibility")
            }
        }
    }
}
