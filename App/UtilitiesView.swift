import SwiftUI

/// Todas a la vista, con su interruptor. Las opciones de la elegida, en la columna.
struct UtilitiesView: View {
    let chosen: Utility

    var body: some View {
        // Las que necesitan todo el ancho no se quedan elegidas: abren su pantalla.
        let chosen = chosen.isWide ? .awake : chosen, count = Utility.allCases.count(where: \.isOn)
        HStack(spacing: 0) {
            Page(spacing: 20) {
                PageHeader(title: String(localized: "Utilidades"),
                           line: count == 0 ? String(localized: "Ninguna encendida") : counted(count, String(localized: "encendida"), String(localized: "encendidas")))
            } content: {
                PermissionNotice()
                ToolsMenuEditor()
                VStack(spacing: 0) {
                    ForEach(Utility.allCases) { utility in
                        UtilityRow(utility: utility, isChosen: utility == chosen)
                        if utility.isOn || utility.isBlocked { UtilityWarnings(utility: utility).inRow(leading: 56) }
                    }
                }
                .rowsCard()
            }
            SideColumn(title: chosen.name) {
                UtilityOptions(utility: chosen)
                MenuToggle(utility: chosen)
            } footer: {}.id(chosen)
        }
        .refreshesUtilities()
    }
}

/// La pantalla de una utilidad que necesita todo el ancho: su interruptor, sus avisos y sus opciones.
struct UtilityView: View {
    @Environment(Utilities.self) private var utilities
    let utility: Utility

    var body: some View {
        let isOn = utility.isOn, isBlocked = utility.isBlocked
        Page(spacing: 20) {
            HStack(alignment: .top, spacing: 6) {
                Button("Volver a Utilidades", systemImage: "chevron.left") { Place(.tools).save() }
                    .buttonStyle(IconStyle()).fontWeight(.semibold).keyboardShortcut(.cancelAction).help("Volver a Utilidades").padding(.top, 2).padding(.leading, -8)
                PageHeader(title: utility.name, line: utility.text)
            }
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
                Toggle(utility.name, isOn: Binding { isOn } set: { utility.isOn = $0 }).labelsHidden().toggleStyle(.gust)
            }
            .frame(minHeight: 36).card()
            if isOn { UtilityWarnings(utility: utility) }
            VStack(alignment: .leading, spacing: 12) {
                UtilityOptions(utility: utility)
                MenuToggle(utility: utility)
            }
            .card()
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

extension Utility {
    /// Sus opciones no caben en la columna.
    var isWide: Bool { self == .edges || self == .menuBar }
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
        case .pocket: String(localized: "Lleva archivos al borde y sácalos donde los necesites.")
        case .clipboard: String(localized: "Lo último que copiaste, a mano en el borde.")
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
            if utilities.notesShortcutFailed { Notice(String(localized: "macOS no deja usar ese atajo. Elige otro.")) }
            if let copy = store.damaged {
                Notice(String(localized: "El archivo de tus notas estaba dañado. Aquí están las que se han podido leer; el original se ha guardado aparte."), action: String(localized: "Ver en Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([copy])
                    store.forgetDamaged()
                }
            }
            if store.isUnsaved { Notice(String(localized: "Lo último que has escrito no se ha podido guardar. Mira si el disco está lleno.")) }
            if store.isSyncing, case .failed(let failure) = store.status {
                switch failure {
                case .notAllowed:
                    Notice(String(localized: "Para sincronizar, activa Notas dentro de Brisa en Automatización."), action: String(localized: "Abrir Ajustes")) { openPrivacySettings("Privacy_Automation") }
                case .noFolder: Notice(String(localized: "La carpeta ya no está en Notas. Elige otra."))
                case .noAnswer: Notice(String(localized: "Notas no ha respondido. Lo que escribas sigue guardado en este Mac."), action: String(localized: "Reintentar")) { store.sync() }
                }
            } else if store.isSyncing && !utilities.isTrusted {
                Notice(String(localized: "Para que las casillas se puedan marcar en Notas, activa Brisa en Accesibilidad."), action: String(localized: "Abrir Ajustes")) { openPrivacySettings("Privacy_Accessibility") }
            }
        case .menuBar:
            switch MenuBarIcons.shared.problem {
            case .noAccess: Notice(String(localized: "Brisa ya no puede usar la carpeta de macOS con los iconos de la barra."), action: String(localized: "Dar acceso…")) { MenuBarIcons.shared.retry() }
            case .failed: Notice(String(localized: "macOS no ha dejado cambiar los iconos. También puedes hacerlo en Ajustes del Sistema → Barra de menús."), action: String(localized: "Reintentar")) { MenuBarIcons.shared.retry() }
            case nil: EmptyView()
            }
        case .keyboard:
            switch utilities.keyboardProblem {
            case .needsPermission: Notice(String(localized: "Para bloquearlo, activa Brisa en Accesibilidad y vuelve a pulsar el interruptor."), action: String(localized: "Abrir Ajustes")) { openPrivacySettings("Privacy_Accessibility") }
            case .failed: Notice(String(localized: "macOS no ha dejado bloquearlo. Quita Brisa de la lista de Accesibilidad, vuelve a añadirla y ábrela de nuevo."), action: String(localized: "Abrir Ajustes")) { openPrivacySettings("Privacy_Accessibility") }
            case nil: EmptyView()
            }
            if utilities.keyboardGetsThrough { Notice(String(localized: "Una app abierta protege lo que escribes en ella, y ahí las teclas siguen funcionando. Haz clic en otra ventana antes de limpiar.")) }
        case .clipboard:
            if ClipStore.shared.isDenied { Notice(String(localized: "Da permiso a Brisa en Ajustes del Sistema, en Pegar desde otras apps."), action: String(localized: "Abrir Ajustes")) { openPrivacySettings("Privacy_Pasteboard") } }
            if !utilities.isTrusted {
                Notice(String(localized: "Para pegar lo que elijas, activa Brisa en Accesibilidad. Mientras tanto, solo se copia."), action: String(localized: "Abrir Ajustes")) { openPrivacySettings("Privacy_Accessibility") }
            }
            if utilities.clipboardShortcutFailed { Notice(String(localized: "macOS no deja usar ese atajo. Elige otro.")) }
        case .awake, .gestures, .pocket: EmptyView()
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
    /// Con el puntero encima de una opción, el dibujo enseña esa.
    @State private var pointed: Device?
    private enum Device { case mouse, trackpad }

    var body: some View {
        @Bindable var utilities = utilities
        @Bindable var store = store
        switch utility {
        case .awake:
            Text("Durante").lettering(.strong).accessibilityHidden(true)
            Choices(title: String(localized: "Durante"), options: Utilities.Duration.allCases, selection: $utilities.duration) { $0.title }
            Toggle("Dejar que se apague la pantalla", isOn: $utilities.allowsDisplaySleep)
            note(String(localized: "Al cerrar la tapa se duerme igual."))
        case .scroll:
            let device = pointed ?? (utilities.reversesTrackpad && !utilities.reversesMouse ? .trackpad : .mouse)
            let isReversed = utilities.reversesWheel && (device == .mouse ? utilities.reversesMouse : utilities.reversesTrackpad)
            HowTo(scene: .scroll(onTrackpad: device == .trackpad, follows: EdgeControl.isNatural(isReversed: isReversed)))
            Toggle("Ratón", isOn: utilities.option(\.reversesMouse, of: \.reversesWheel)).onHover { if $0 { pointed = .mouse } }
            Toggle("Trackpad y Magic Mouse", isOn: utilities.option(\.reversesTrackpad, of: \.reversesWheel)).onHover { if $0 { pointed = .trackpad } }
        case .middleClick:
            HowTo(scene: .middleClick(withFingers: pointed.map { $0 == .trackpad } ?? (utilities.middleWithFingers || !utilities.middleWithButtons)))
            Toggle("Con tres dedos en el trackpad", isOn: utilities.option(\.middleWithFingers, of: \.middleClick)).onHover { if $0 { pointed = .trackpad } }
            if utilities.middleWithFingers { note(String(localized: "Puede coincidir con «Consultar» y «Arrastrar con tres dedos».")) }
            Toggle("Con los dos botones del ratón a la vez", isOn: utilities.option(\.middleWithButtons, of: \.middleClick)).onHover { if $0 { pointed = .mouse } }
            if utilities.middleWithButtons { note(String(localized: "Al mantener pulsado un botón, el clic tarda 0,05 segundos más.")) }
        case .gestures:
            HowTo(scene: .mouse)
            note(String(localized: "A los lados cambia de escritorio, uno por gesto. Arriba abre Mission Control. Abajo muestra las ventanas de la app."))
            note(String(localized: "Al mantener pulsado un botón, el clic tarda 0,05 segundos más."))
            note(utilities.buttonsMakeMiddleClick ? String(localized: "Si no mueves el ratón, es un clic central.") : String(localized: "Si no mueves el ratón, no pasa nada."))
        case .edges:
            TrackpadMap(actions: Binding { utilities.edgeActions } set: { new in
                // Elegir algo la enciende; quitarlo, no.
                let turnsOn = !utilities.trackpadEdges && new.adds(to: utilities.edgeActions)
                utilities.edgeActions = new
                if turnsOn { utilities.trackpadEdges = true }
            })
            FlowRow(spacing: 12) {
                HStack(spacing: 12) {
                    Text("Sensibilidad").accessibilityHidden(true)
                    Segments(title: String(localized: "Sensibilidad"), options: EdgeActions.Speed.allCases, selection: $utilities.edgeActions.speed, name: \.name)
                }
                .padding(.trailing, 12)
                Toggle("Vibrar un poco a cada paso", isOn: $utilities.edgesVibrate).frame(minHeight: 28)
            }
            if utilities.edgeActions.slides.contains(.timer) { TimerSoundRow() }
            note(String(localized: "Desliza justo por el borde. El puntero no se mueve mientras tanto."))
            let edges = utilities.edgeActions.slides
            if !edges.isDisjoint(with: [.volume, .brightness]) { note(String(localized: "Mantén ⌥ para afinar el volumen y el brillo.")) }
            if edges.contains(.undo) { note(String(localized: "Hacia la izquierda o hacia abajo deshace; al revés, rehace.")) }
            if edges.contains(.cursor) { note(String(localized: "El cursor va letra a letra en los bordes de arriba y abajo, y línea a línea en los laterales.")) }
            if edges.contains(.keyboardLight) { note(String(localized: "Con mucha luz en la habitación, macOS apaga la del teclado y no deja cambiarla.")) }
            if edges.contains(.seek) { note(String(localized: "Adelantar va de 5 en 5 segundos y mueve lo que salga en «Ahora suena». Con Música o Spotify, macOS puede pedir permiso la primera vez. Otras apps pueden no permitirlo.")) }
            if edges.contains(.windows) { note(String(localized: "Al deslizar recorres las ventanas; al levantar el dedo vas a la elegida.")) }
            if edges.contains(.clips) { note(String(localized: "Desliza para recorrer lo que has copiado; al levantar el dedo se pega donde estés escribiendo.")) }
            if edges.contains(.clips) && !utilities.clipboard { note(String(localized: "Para pegar algo copiado, enciende también Historial del portapapeles.")) }
            if edges.contains(.timer) { note(String(localized: "El temporizador empieza al levantar el dedo. Mantén ⌥ mientras deslizas para afinar los segundos; para menos de un minuto, mantenla desde el principio. Lo que queda se ve en la barra de menús, y se pierde si sales de Brisa.")) }
            if !edges.isDisjoint(with: [.clips, .timer]) { note(String(localized: "Si te arrepientes, vuelve atrás del todo, aparta el dedo del borde o pulsa Esc.")) }
            if !utilities.edgeNotes && !utilities.edgeActions.taps.union(utilities.edgeActions.flicks.values).isDisjoint(with: [.notes]) { note(String(localized: "Para ver las notas, enciende también Notas.")) }
            if !utilities.edgeActions.taps.isEmpty { note(String(localized: "Para deslizar por el borde, empieza fuera de la esquina.")) }
            if !utilities.edgeActions.taps.isEmpty { note(String(localized: "Los toques en una esquina en uso no hacen clic. Si aprietas, sí.")) }
        case .windows:
            HowTo(scene: .windows(held: utilities.switcherShortcut.modifierSymbols, key: utilities.switcherShortcut.keyName))
            ShortcutField(shortcut: Binding { utilities.switcherShortcut } set: { utilities.switcherShortcut = $0 ?? .commandTab }, usual: .commandTab, others: [utilities.notesShortcut, utilities.clipboardShortcut])
            let held = utilities.switcherShortcut.modifierSymbols, key = utilities.switcherShortcut.keyName
            note(String(localized: "Mantén \(held) y pulsa \(key) para avanzar; con Mayúsculas, hacia atrás. Al soltar \(held) vas a la ventana elegida."))
            if utilities.switcherShortcut.replacesSystem { note(String(localized: "Sustituye al ⌘ Tab de macOS mientras está encendido.")) }
        case .notes:
            HowTo(scene: .notes(onLeft: utilities.notesOnLeft))
            sidePicker($utilities.notesOnLeft)
            note(String(localized: "Para cambiar el orden, arrastra un punto o usa «Subir» y «Bajar» en el menú de la nota."))
            ShortcutField(shortcut: $utilities.notesShortcut, others: [utilities.switcherShortcut, utilities.clipboardShortcut])
            note(String(localized: "Saca la barra desde cualquier app. Elige con las flechas, abre con Intro y ciérrala con Esc."))
            fullScreenToggle
            Toggle("Verlas también en el iPhone, con la app Notas", isOn: $store.isSyncing)
            if store.isSyncing {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Carpeta de Notas").lettering(.strong).accessibilityHidden(true)
                    FolderMenu(name: store.folder?.name ?? "Brisa") {
                        if !store.folders.contains(where: { $0.name == "Brisa" }) { Button("Brisa") { store.choose(nil) } }
                        ForEach(store.folders, id: \.self) { folder in Button(folder.name) { store.choose(folder) } }
                    }
                }
                .task { await store.loadFolders() }
                note(String(localized: "Brisa solo lee esa carpeta: sus 30 notas más recientes. No hace falta tener Notas abierta: Brisa la abre escondida un momento y la cierra. macOS pide permiso la primera vez."))
            } else { note(String(localized: "Ahora se guardan solo en este Mac. Si lo enciendes, Brisa se las pasa a la app Notas, que puede subirlas a tu iCloud.")) }
        case .pocket:
            HowTo(scene: .pocket(onLeft: utilities.pocketOnLeft))
            sidePicker($utilities.pocketOnLeft)
            note(String(localized: "Los archivos se quedan en su sitio, y al moverlos el bolsillo los sigue. Al sacarlos a otra carpeta se mueven, como en Finder; con ⌥ se copian."))
            Toggle("Quitar del bolsillo lo que saques", isOn: $utilities.shelfForgets)
            note(String(localized: "Al soltarlo en otro sitio deja de estar en el bolsillo. El archivo no se borra."))
            fullScreenToggle
        case .clipboard:
            HowTo(scene: .clipboard(onLeft: utilities.clipboardOnLeft))
            sidePicker($utilities.clipboardOnLeft)
            ShortcutField(shortcut: $utilities.clipboardShortcut, others: [utilities.switcherShortcut, utilities.notesShortcut])
            note(String(localized: "Abre la lista desde cualquier app. Elige con las flechas y cópialo con Intro; luego pégalo con ⌘V."))
            note(String(localized: "Recuerda las 30 últimas cosas: textos, enlaces, imágenes y archivos. No salen de tu Mac y se borran al salir de Brisa."))
            note(String(localized: "Las contraseñas que tu gestor marca como secretas no se guardan. Las que copies de otro sitio, sí."))
            fullScreenToggle
        case .menuBar:
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) { MenuBarOptions() }.frame(maxWidth: .infinity, alignment: .leading)
                HowTo(scene: .menuBar).frame(width: 230)
            }
        case .keyboard:
            note(String(localized: "Para desbloquearlo, apaga este interruptor o pulsa «Teclado» en el panel de la barra de menús."))
            note(String(localized: "También se desbloquea solo al bloquear la pantalla, al dormirse el Mac y al salir de Brisa."))
            note(String(localized: "El botón de encendido y Touch ID siguen funcionando: no los mantengas pulsados."))
        }
    }

    private func note(_ text: String) -> some View { Text(text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }

    @ViewBuilder private func sidePicker(_ isOnLeft: Binding<Bool>) -> some View {
        Text("Lado de la pantalla").lettering(.strong).accessibilityHidden(true)
        Segments(title: String(localized: "Lado de la pantalla"), options: [true, false], selection: isOnLeft) { $0 ? String(localized: "Izquierdo") : String(localized: "Derecho") }
    }
    /// La misma opción en las tres que asoman por el borde.
    private var fullScreenToggle: some View {
        Toggle("Ocultar lo del borde cuando haya una app a pantalla completa", isOn: Binding { utilities.notesHideInFullScreen } set: { utilities.notesHideInFullScreen = $0 })
    }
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

/// Pulsar la fila enseña sus opciones; el interruptor es otro control.
private struct UtilityRow: View {
    let utility: Utility
    let isChosen: Bool

    var body: some View {
        let isBlocked = utility.isBlocked, isOn = utility.isOn, name = utility.name
        HStack(spacing: 12) {
            Button { Place(.tools, utility).save() } label: {
                HStack(spacing: 12) {
                    Glyph(icon: utility.icon, size: 36, fill: isBlocked ? .caution : isOn ? .on : .neutral)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(name).lettering(.strong)
                            if utility.isWide { Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true) }
                        }
                        Text(utility.text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading).padding(.vertical, 7)
                    Spacer(minLength: 0)
                    if let status = isBlocked ? String(localized: "Falta permiso") : utility.status {
                        Text(status).monospacedDigit().foregroundStyle(isBlocked ? Palette.ink : Palette.muted).lineLimit(1).fixedSize()
                    }
                }
                .frame(minHeight: 60)
            }
            .buttonStyle(BareStyle()).accessibilityHint("Opciones de \(name)").accessibilityAddTraits(isChosen ? .isSelected : [])
            Toggle(name, isOn: Binding { isOn } set: { utility.isOn = $0 }).labelsHidden().toggleStyle(.gust)
        }
        .row(minHeight: 60, isChosen: isChosen)
    }
}

/// Una de varias, en vertical: para la columna, donde `Segments` no cabe.
private struct Choices<Value: Hashable>: View {
    @Environment(\.theme) private var theme
    let title: String
    let options: [Value]
    @Binding var selection: Value
    let name: (Value) -> String

    var body: some View {
        VStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isActive = option == selection
                HStack(spacing: 8) {
                    Text(name(option)).fontWeight(isActive ? .semibold : .regular)
                    Spacer(minLength: 0)
                    if isActive { Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)) }
                }
                .foregroundStyle(isActive ? theme.onAccent : Palette.ink)
                .padding(.horizontal, 10).frame(height: 32)
                .background(isActive ? theme.accent : .clear, in: .rect(cornerRadius: 10, style: .continuous))
                .contentShape(.rect)
                .onClick { selection = option }
            }
        }
        .contentShape(.focusEffect, .rect(cornerRadius: 12))
        .focusable(interactions: .activate)
        .onMoveCommand { direction in
            guard let index = options.firstIndex(of: selection) else { return }
            switch direction {
            case .up where index > 0: selection = options[index - 1]
            case .down where index < options.count - 1: selection = options[index + 1]
            default: break
            }
        }
        .accessibilityRepresentation {
            Picker(title, selection: $selection) { ForEach(options, id: \.self) { Text(name($0)) } }
        }
    }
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

/// Al elegir uno se oye un momento.
private struct TimerSoundRow: View {
    @AppStorage(TimerSound.key) private var sound = TimerSound.radar

    var body: some View {
        HStack(spacing: 12) {
            Text("Sonido del temporizador").accessibilityHidden(true)
            PillMenu(name: sound.name, symbol: sound == .none ? "speaker.slash" : "speaker.wave.2", label: String(localized: "Sonido del temporizador") + ": " + sound.name) {
                // Sin etiqueta en vez de `labelsHidden`, que con el tema puesto deja en blanco también los nombres.
                Picker(selection: Binding { sound } set: { choose($0) }) { ForEach(TimerSound.allCases, id: \.self) { Text($0.name) } } label: { EmptyView() }
                    .pickerStyle(.inline)
            }
            if sound != .none { Button("Escuchar") { choose(sound) }.buttonStyle(.pill) }
        }
        .onDisappear { Ringer.stop() }
    }

    private func choose(_ new: TimerSound) {
        sound = new
        Ringer.play(new, for: 5)
    }
}
