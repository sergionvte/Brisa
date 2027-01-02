import SwiftUI

extension Color {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) {
            color($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

extension CleanupCategory {
    var title: String {
        switch self {
        case .caches: String(localized: "Archivos que las apps recrean")
        case .temporary: String(localized: "Archivos de paso")
        case .logs: String(localized: "Registros")
        case .xcode: String(localized: "Restos de Xcode")
        case .simulators: String(localized: "Simuladores")
        case .runtimes: String(localized: "Sistemas de simulador")
        case .orphans: String(localized: "Restos de apps que ya no tienes")
        case .trash: String(localized: "Papelera")
        }
    }
    /// En «Revísalo antes» de Xcode solo entran las versiones archivadas, que no son restos.
    func title(isReview: Bool) -> String { isReview && self == .xcode ? String(localized: "Versiones archivadas de Xcode") : title }
    var icon: BrisaIcon {
        switch self {
        case .caches: .caches
        case .temporary: .temporary
        case .logs: .logs
        case .xcode: .hammer
        case .simulators: .phone
        case .runtimes: .layers
        case .orphans: .leftovers
        case .trash: .trash
        }
    }
    /// Una línea bajo el nombre: se lee antes de marcar nada. En «Revísalo antes», de Xcode solo entran las versiones archivadas.
    func note(isReview: Bool) -> RowNote {
        switch self {
        case .caches: isReview ? .init(String(localized: "De la carpeta oculta .cache. Algunos programas guardan ahí claves o modelos: revisa cada uno."), .caution) : .init(String(localized: "Cachés: sirven para ir más rápido y vuelven a crearse solos."))
        case .temporary: .init(String(localized: "Nadie los ha tocado en 3 días."))
        case .logs: .init(String(localized: "Notas que dejan las apps sobre su funcionamiento."))
        case .xcode: isReview ? .init(String(localized: "Versiones archivadas de tus apps: Xcode no puede volver a crearlas."), .caution) : .init(String(localized: "Xcode los vuelve a crear al compilar."))
        case .simulators: .init(String(localized: "Se borran del todo, con las apps y datos que tengan dentro."), .danger)
        case .runtimes: .init(String(localized: "Sus simuladores no funcionarán hasta que los descargues otra vez en Xcode."), .caution)
        case .orphans: .init(String(localized: "Puede haber datos tuyos, como partidas guardadas. Revisa cada uno."), .caution)
        case .trash: .init(String(localized: "Se vacía entera, con todo lo que tenga dentro."), .danger)
        }
    }
    /// Solo le interesan a quien programa.
    var isForDevelopers: Bool { self == .xcode || self == .simulators || self == .runtimes }
}

/// Si algo se podrá recuperar después de limpiarlo. Se lee antes de marcarlo, y no depende del color.
struct RecoveryLine: View {
    let isRecoverable: Bool
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: isRecoverable ? "arrow.uturn.backward" : "xmark.octagon.fill").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isRecoverable ? Palette.muted : Palette.danger).accessibilityHidden(true)
            Text(isRecoverable ? String(localized: "Se puede recuperar de la papelera") : String(localized: "No se puede recuperar")).lettering(.caption).fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
        }
    }
}

/// Lo que se dice bajo el nombre de una fila que se despliega. El color va solo en el icono: el texto se lee igual.
struct RowNote {
    enum Tone { case plain, caution, danger }
    let text: String
    let tone: Tone
    init(_ text: String, _ tone: Tone = .plain) { (self.text, self.tone) = (text, tone) }
}

extension MemorySnapshot.Pressure {
    var title: String {
        switch self {
        case .normal: String(localized: "Va desahogada")
        case .warning: String(localized: "Va justa")
        case .critical: String(localized: "Está al límite")
        }
    }
    var headline: String { String(localized: "La memoria \(title.uncapitalized)") }
    var isTight: Bool { self != .normal }
    var advice: String { isTight ? String(localized: "Cierra lo que no uses.") : String(localized: "No hace falta cerrar nada.") }
    var symbol: String {
        switch self {
        case .normal: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        }
    }
}

extension String { var uncapitalized: String { prefix(1).lowercased() + dropFirst() } }
extension Double { var asPercent: String { formatted(.percent.precision(.fractionLength(0))) } }

/// Colores comunes a todos los temas. Los que cambian están en `ThemeColors`.
enum Palette {
    static let ink = Color.dynamic(0x10272B, 0xEEF5F3)
    /// Texto secundario directamente sobre el fondo de color.
    static let soft = Color.dynamic(0x3C5254, 0xBDCDCB)
    /// Texto secundario sobre una tarjeta; sobre el fondo no se lee bien.
    static let muted = Color.dynamic(0x48605F, 0xB3C5C3)
    /// Encima del rojo.
    static let onDanger = Color.dynamic(0xFFFFFF, 0x10272B)
    static let danger = Color.dynamic(0xB3261E, 0xFF9A8A)
    static let dangerFill = Color.dynamic(0xFCE4E1, 0x48302F)
    static let cautionFill = Color.dynamic(0xFFF0D2, 0x3D3A22)
    static let cautionIcon = Color.dynamic(0x8A5200, 0xFFC24B)
}

extension EnvironmentValues {
    /// Dentro de una tarjeta o una hoja los rellenos neutros son `chip`; sobre el fondo, `card`.
    @Entry var isOnCard = false
    /// Dentro del panel de la ventana los grupos no llevan tarjeta: el panel ya lo es.
    @Entry var isInPanel = false
}

// MARK: Letra y medidas

enum Lettering { case display, title, section, strong, caption }

extension View {
    func lettering(_ style: Lettering) -> some View {
        let (size, weight, tracking): (CGFloat, Font.Weight, CGFloat) = switch style {
        case .display: (40, .semibold, -0.4)
        case .title: (26, .semibold, -0.26)
        case .section: (17, .semibold, 0)
        case .strong: (13, .semibold, 0)
        case .caption: (11, .regular, 0)
        }
        // Redonda, como la racha, solo en títulos: la de leer es la de siempre.
        let design: Font.Design = switch style { case .display, .title, .section: .rounded; case .strong, .caption: .default }
        return font(.system(size: size, weight: weight, design: design)).tracking(tracking).monospacedDigit()
    }
    /// Titular de hasta dos líneas que nunca se encoge.
    func headline(_ style: Lettering) -> some View {
        lettering(style).lineLimit(3).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    /// Ancho común del contenido.
    func pageWidth(_ alignment: Alignment = .center) -> some View {
        frame(maxWidth: 760, alignment: .leading).padding(.horizontal, 24).frame(maxWidth: .infinity, alignment: alignment)
    }
    /// Tarjeta lisa y opaca. Sin sombra a propósito: se guardaría como una imagen del tamaño de cada tarjeta.
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardSurface(padding: padding, isRows: false))
    }
    /// Tarjeta de filas: cada fila pone el resto del margen, que es donde se ve su realce.
    func rowsCard() -> some View { modifier(CardSurface(padding: 8, isRows: true)) }
    /// El panel de cada pantalla: sube por detrás de la barra de herramientas.
    func windowPanel() -> some View { modifier(WindowSurface(isColumn: false)) }
    /// La columna de al lado, en relieve.
    func sideColumn(_ label: String) -> some View {
        padding(16).frame(width: 248).modifier(WindowSurface(isColumn: true)).padding(.leading, 10)
            .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
    func row(minHeight: CGFloat = 44, isChosen: Bool = false) -> some View { modifier(RowSurface(minHeight: minHeight, isChosen: isChosen)) }
    /// Aviso debajo de su fila, alineado con el nombre.
    func inRow(leading: CGFloat = 36) -> some View { padding(.leading, leading).padding(.trailing, 8).padding(.bottom, 8) }
    /// Borde que solo aparece con «Aumentar contraste».
    func contrastBorder(_ shape: some InsettableShape) -> some View { modifier(ContrastBorder(shape: shape)) }
}

private struct ContrastBorder<S: InsettableShape>: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    let shape: S
    func body(content: Content) -> some View {
        content.overlay { if contrast == .increased { shape.strokeBorder(Palette.ink.opacity(0.3)).allowsHitTesting(false) } }
    }
}

private struct WindowSurface: ViewModifier {
    @Environment(\.theme) private var theme
    let isColumn: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content.environment(\.isOnCard, !isColumn).environment(\.isInPanel, !isColumn)
            .background { (isColumn ? theme.chip : theme.card).clipShape(shape).contrastBorder(shape).padding(.top, 10).ignoresSafeArea(edges: .vertical) }
    }
}

private struct CardSurface: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.isInPanel) private var isInPanel
    let padding: CGFloat
    let isRows: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let content = content.frame(maxWidth: .infinity, alignment: .leading).environment(\.isOnCard, true)
        // En el panel, el realce de las filas sobresale y su texto queda alineado con el titular.
        if isInPanel { content.padding(.horizontal, isRows ? -8 : 0) } else { content.padding(padding).background(theme.card, in: shape).contrastBorder(shape) }
    }
}

private struct RowSurface: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.isOnCard) private var isOnCard
    @State private var isHovering = false
    let minHeight: CGFloat
    let isChosen: Bool
    func body(content: Content) -> some View {
        content.padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .background(isHovering || isChosen ? theme.chip : .clear, in: .rect(cornerRadius: 10, style: .continuous))
            // Con el realce, los rellenos de dentro pasan a `card`: en `chip` no se verían.
            .environment(\.isOnCard, isOnCard && !isHovering && !isChosen)
            .contentShape(.rect)
            .onHover { isHovering = $0 }
    }
}

/// Página con desplazamiento: titular y sus bloques.
struct Page<Header: View, Content: View>: View {
    /// Del titular al primer bloque: 20 si es una fila de carpetas o una sola tarjeta.
    var spacing: CGFloat = 24
    /// Sin columna al lado, el contenido empieza donde en las demás pantallas.
    var alignment = Alignment.center
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content
    /// Con la barra de desplazamiento siempre a la vista, el contenido es más estrecho que el panel.
    /// Es un tope y no un ancho fijo: fijo, la ventana ya no podría estrecharse.
    /// Sin un mínimo, macOS calcula el alto con una palabra por línea y el contenido se sale por arriba.
    @State private var width: CGFloat?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Fijo: si se desplazara, acabaría bajo la barra de herramientas, que se queda con los clics.
            VStack(alignment: .leading, spacing: 0) { header }.pageWidth(alignment).frame(minWidth: 360, maxWidth: width).padding(.top, 12).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) { content }.pageWidth(alignment).padding(.top, spacing - 8).padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.width } action: { _, new in width = new }
        }
        .windowPanel()
    }
}

/// Titular de página, una línea si hace falta y, a la derecha, sus controles.
struct PageHeader<Trailing: View>: View {
    let title: String
    var line: String?
    var isBusy = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Los controles no se mueven: en la ventana pequeña es el titular el que pasa a dos líneas.
            HStack(alignment: .top, spacing: 12) {
                heading.fixedSize(horizontal: false, vertical: true).frame(minHeight: 30)
                Spacer(minLength: 0)
                trailing.fixedSize()
            }
            if let line { Text(line).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityElement(children: .contain)
    }

    private var heading: some View {
        HStack(spacing: 12) {
            Text(title).headline(.title)
            if isBusy { ProgressView().controlSize(.small) }
        }
    }
}
extension PageHeader where Trailing == EmptyView {
    init(title: String, line: String? = nil, isBusy: Bool = false) { self.init(title: title, line: line, isBusy: isBusy) { EmptyView() } }
}

/// Los controles de una cabecera: «Actualizar» y, si las hay, sus pestañas.
struct HeaderTools<Tabs: View>: View {
    let isDisabled: Bool
    let refresh: () -> Void
    @ViewBuilder var tabs: Tabs
    var body: some View {
        HStack(spacing: 8) {
            Button("Actualizar", systemImage: "arrow.clockwise", action: refresh).buttonStyle(IconStyle(isFilled: true)).fontWeight(.semibold)
                .keyboardShortcut("r").help("Actualizar").disabled(isDisabled)
            tabs
        }
    }
}
extension HeaderTools where Tabs == EmptyView {
    init(isDisabled: Bool, refresh: @escaping () -> Void) { self.init(isDisabled: isDisabled, refresh: refresh) { EmptyView() } }
}

/// Buscar dentro de una pantalla. ⌘F lleva aquí y Esc lo vacía.
struct SearchField: View {
    @Environment(\.theme) private var theme
    @FocusState private var isFocused: Bool
    let prompt: LocalizedStringKey
    @Binding var text: String
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Palette.muted)).textFieldStyle(.plain).focused($isFocused).onExitCommand { text = "" }
            if !text.isEmpty { Button("Vaciar", systemImage: "xmark.circle.fill") { text = "" }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.muted).help("Vaciar") }
        }
        .padding(.horizontal, 11).frame(height: 32).background(theme.track, in: shape).contrastBorder(shape)
        .overlay { if isFocused { shape.strokeBorder(theme.accent, lineWidth: 2) } }
        .background { Button("") { isFocused = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true) }
        .contentShape(.rect).onTapGesture { isFocused = true }
    }
}

/// Título de un bloque, sobre el fondo y fuera de su tarjeta, con su dato a la derecha.
struct BlockTitle: View {
    let title: String
    var value: String?
    var isCaution = false
    /// Con flechas debajo, alinea la cifra con las de las filas.
    var isOverRows = false
    /// En el panel de la barra.
    var isSmall = false
    @Environment(\.isOnCard) private var isOnCard

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if isCaution { CautionIcon(size: 15) }
            Text(title).lettering(isSmall ? .strong : .section)
            Spacer(minLength: 0)
            if let value { Text(value).font(.system(size: isSmall ? 11 : 13)).monospacedDigit().foregroundStyle(isOnCard ? Palette.muted : Palette.soft).padding(.trailing, isOverRows ? 28 : 0) }
        }
        .lineLimit(1).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// Título y, a 10, su tarjeta.
struct Block<Content: View>: View {
    let title: BlockTitle
    @ViewBuilder let content: Content

    init(_ title: String, value: String? = nil, isCaution: Bool = false, isOverRows: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = BlockTitle(title: title, value: value, isCaution: isCaution, isOverRows: isOverRows)
        self.content = content()
    }
    var body: some View { VStack(alignment: .leading, spacing: 10) { title; content } }
}

// MARK: Botones

/// Botones de esquinas suaves. En una fila (`inline`) solo se ve el texto hasta que se pasa el ratón o llega el foco.
struct PillStyle: ButtonStyle {
    enum Kind { case primary, danger, secondary, inline }
    var kind = Kind.secondary
    @Environment(\.theme) private var theme
    @Environment(\.controlSize) private var size
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isOnCard) private var isOnCard
    @State private var isHovering = false

    private var fill: Color {
        switch kind {
        case .primary: theme.accent
        case .danger: Palette.danger
        case .secondary: isOnCard ? theme.chip : theme.card
        // La fila ya está en `chip` con el ratón encima.
        case .inline: isHovering ? theme.card : isFocused ? theme.chip : .clear
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let isFilled = kind == .primary || kind == .danger, isTall = isFilled || size == .large
        // Lo que aún no se puede pulsar es un contorno: apagado del todo no se leería.
        let isHollow = isFilled && !isEnabled, shape = RoundedRectangle(cornerRadius: isTall ? 11 : 9, style: .continuous)
        let label = configuration.label
            .lettering(.strong).lineLimit(1)
            .padding(.horizontal, isTall ? 18 : 14).frame(minHeight: isTall ? 36 : 28)
            .foregroundStyle(isHollow ? Palette.muted : kind == .primary ? theme.onAccent : kind == .danger ? Palette.onDanger : Palette.ink)
            .background {
                if isHollow { shape.strokeBorder(Palette.muted, lineWidth: 1.5) } else {
                    shape.fill(fill)
                    if kind == .primary || kind == .secondary { HoverGust(isHovering: isHovering && isEnabled, color: kind == .primary ? theme.onAccent.opacity(0.6) : theme.accent, radius: isTall ? 11 : 9, isInset: kind == .primary) }
                }
            }
        Group { if kind == .secondary { label.contrastBorder(shape) } else { label } }
            .opacity(!isEnabled && !isHollow ? 0.4 : isHovering && isEnabled && kind == .danger ? 0.88 : 1).pressable(configuration.isPressed, isHovering: isHovering)
            .contentShape(shape).contentShape(.focusEffect, shape)
            .onHover { isHovering = $0 }
    }
}
extension ButtonStyle where Self == PillStyle {
    static var pill: PillStyle { PillStyle() }
    static var primaryPill: PillStyle { PillStyle(kind: .primary) }
    static var inlinePill: PillStyle { PillStyle(kind: .inline) }
}

/// Botón de solo icono, de 28.
struct IconStyle: ButtonStyle {
    /// Con fondo también en reposo.
    var isFilled = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.theme) private var theme
    @Environment(\.isOnCard) private var isOnCard
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly).sways(isHovering)
            .frame(width: 28, height: 28)
            .background(isFilled && isHovering && isEnabled ? theme.glow : isFilled || isHovering ? isOnCard ? theme.chip : theme.card : .clear, in: .rect(cornerRadius: 9, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4).pressable(configuration.isPressed, isHovering: isHovering, scale: 0.9)
            .contentShape(.rect).contentShape(.focusEffect, .rect(cornerRadius: 9))
            .onHover { isHovering = $0 }
    }
}

/// El tacto común: cede en el mismo instante en que se pulsa y vuelve con un muelle al soltar.
private struct Pressable: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPressed: Bool, isHovering: Bool, scale: Double
    func body(content: Content) -> some View {
        content.opacity(isPressed ? 0.8 : 1).scaleEffect(isPressed && !reduceMotion ? scale : 1)
            .animation(isPressed ? .easeOut(duration: 0.06) : .snappy(duration: 0.25), value: isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}
extension View {
    func pressable(_ isPressed: Bool, isHovering: Bool = false, scale: Double = 0.97) -> some View {
        modifier(Pressable(isPressed: isPressed, isHovering: isHovering, scale: scale))
    }
}

/// Contenido pulsable sin cápsula: filas que se despliegan y líneas que llevan a otra pantalla.
struct BareStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressable(configuration.isPressed)
            .contentShape(.rect).contentShape(.focusEffect, .rect(cornerRadius: 10))
    }
}

/// Un botón sin aspecto ni foco propios. `onTapGesture` pierde el primer clic si hay otra app delante; un botón, no.
private struct UnstyledButton: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label } }
extension View {
    func onClick(_ action: @escaping () -> Void) -> some View { Button(action: action) { self }.buttonStyle(UnstyledButton()).focusable(false) }
}

/// Elegir carpeta, a la derecha del titular.
struct FolderMenu<Items: View>: View {
    let name: String
    @ViewBuilder let items: Items
    var body: some View { PillMenu(name: name, symbol: "folder", label: String(localized: "Carpeta: \(name)")) { items } }
}

/// Botón que enseña lo elegido y abre un menú para cambiarlo.
struct PillMenu<Items: View>: View {
    let name: String, symbol: String, label: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                Text(name).lineLimit(1).truncationMode(.middle).frame(maxWidth: 200)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }
        }
        .menuStyle(.button).buttonStyle(.pill).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(label)
    }
}

/// Selector propio: el segmentado de macOS toma el acento, que aquí está reservado a lo encendido.
struct Segments<Value: Hashable>: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isOnCard) private var isOnCard
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var places
    private let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
    let title: String
    let options: [Value]
    @Binding var selection: Value
    let name: (Value) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let isActive = option == selection
                // El hueco es siempre el de la semibold: así no bailan los anchos al cambiar.
                Text(name(option)).fontWeight(.semibold).hidden()
                    .overlay { Text(name(option)).fontWeight(isActive ? .semibold : .regular).foregroundStyle(isActive ? Palette.ink : Palette.muted) }
                    .lineLimit(1).padding(.horizontal, 12).frame(height: 24)
                    .matchedGeometryEffect(id: option, in: places)
                    .contentShape(.rect)
                    .onClick { selection = option }
            }
        }
        // Un solo fondo que se desliza hasta lo elegido.
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(scheme == .dark ? theme.chip : theme.card)
                .matchedGeometryEffect(id: selection, in: places, isSource: false).animation(reduceMotion ? nil : .snappy(duration: 0.26), value: selection)
        }
        .padding(3).background(isOnCard ? theme.track : scheme == .dark ? theme.card : theme.ground, in: shape).contrastBorder(shape).fixedSize()
        .contentShape(.focusEffect, shape)
        .focusable(interactions: .activate)
        .onMoveCommand { direction in
            guard let index = options.firstIndex(of: selection) else { return }
            switch direction {
            case .left where index > 0: selection = options[index - 1]
            case .right where index < options.count - 1: selection = options[index + 1]
            default: break
            }
        }
        .accessibilityRepresentation {
            Picker(title, selection: $selection) { ForEach(options, id: \.self) { Text(name($0)) } }
        }
    }
}

/// Foco de las listas propias. Como en las de macOS, solo se dibuja si se usa la navegación con teclado: al hacer clic no aparece.
struct KeyboardRing: View {
    let isFocused: Bool
    let radius: CGFloat
    var body: some View {
        if isFocused && NSApp.isFullKeyboardAccessEnabled {
            RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3).allowsHitTesting(false)
        }
    }
}

// MARK: Iconos y avisos

/// Triángulo de lo que pide atención. El texto que lo acompaña va siempre en tinta.
struct CautionIcon: View {
    var size: CGFloat = 13
    var isDanger = false
    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: size)).foregroundStyle(isDanger ? Palette.danger : Palette.cautionIcon).accessibilityLabel("Atención")
    }
}

/// Advertencia bajo el nombre de una fila.
struct CautionLine: View {
    let text: String
    var isDanger = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            CautionIcon(size: 11, isDanger: isDanger)
            Text(text).lettering(.caption).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Bloque de cuidado o, en rojo, de pérdida de datos.
struct Notice<Content: View>: View {
    var isDanger = false
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 16))
                .foregroundStyle(isDanger ? Palette.danger : Palette.cautionIcon).accessibilityLabel("Atención")
            content.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Palette.ink).padding(12)
        .background(isDanger ? Palette.dangerFill : Palette.cautionFill, in: .rect(cornerRadius: 12, style: .continuous))
        .environment(\.isOnCard, false)
    }
}
extension Notice {
    init(_ text: String, isDanger: Bool = false) where Content == Text { self.init(isDanger: isDanger) { Text(text) } }
    /// Con un botón, siempre secundario.
    init(title: String? = nil, _ text: String, action: String, perform: @escaping () -> Void) where Content == NoticeAction {
        self.init { NoticeAction(title: title, text: text, action: action, perform: perform) }
    }
}
struct NoticeAction: View {
    let title: String?
    let text: String
    let action: String
    let perform: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let title { Text(title).lettering(.strong) }
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action, action: perform).buttonStyle(.pill)
        }
    }
}

// MARK: Filas

extension Binding {
    /// ¿Está `element` en el conjunto? Sirve para casillas y para filas desplegadas.
    func has<Element: Hashable & Sendable>(_ element: Element) -> Binding<Bool> where Value == Set<Element> {
        Binding<Bool> { wrappedValue.contains(element) } set: {
            if $0 { wrappedValue.insert(element) } else { wrappedValue.remove(element) }
        }
    }
}

/// Casilla de un grupo, con estado mixto. Solo toca los elementos que se le dan.
struct GroupCheckbox<ID: Hashable & Sendable>: View {
    let title: String
    let ids: Set<ID>
    @Binding var selection: Set<ID>

    var body: some View {
        // Dos fuentes bastan: si «alguno» y «todos» no coinciden, macOS dibuja el estado mixto.
        Toggle(title, sources: [state(!ids.isDisjoint(with: selection)), state(ids.isSubset(of: selection))], isOn: \.self).labelsHidden()
    }

    private func state(_ isOn: Bool) -> Binding<Bool> {
        Binding { isOn } set: { if $0 { selection.formUnion(ids) } else { selection.subtract(ids) } }
    }
}

/// Fila que se despliega: todo menos la casilla abre y cierra.
struct DisclosureRow<Checkbox: View, Lead: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    var value: String?
    var isMeasuring = false
    var isMuted = false
    var note: RowNote?
    /// Al limpiar: si lo de esta fila se podrá recuperar.
    var isRecoverable: Bool?
    /// Cuánto pesa frente a lo más grande de su lista. Solo donde sobra ancho.
    var share: Share?
    @Binding var isExpanded: Bool
    @ViewBuilder let checkbox: Checkbox
    /// Delante del nombre: un icono o una carpetita.
    @ViewBuilder let lead: Lead

    var body: some View {
        HStack(spacing: 12) {
            checkbox
            Button { withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { isExpanded.toggle() } } label: {
                HStack(spacing: 12) {
                    lead
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).lettering(.strong).lineLimit(note == nil ? 1 : 2).fixedSize(horizontal: false, vertical: note != nil)
                        if let note {
                            if note.tone == .plain { Text(note.text).lettering(.caption).foregroundStyle(Palette.muted) } else { CautionLine(text: note.text, isDanger: note.tone == .danger) }
                        }
                        if let isRecoverable { RecoveryLine(isRecoverable: isRecoverable) }
                    }
                    .multilineTextAlignment(.leading).padding(.vertical, note == nil ? 0 : 8)
                    Spacer(minLength: 0)
                    if isMeasuring { ProgressView().controlSize(.mini) } else if let value {
                        if let share { share }
                        Text(value).monospacedDigit().foregroundStyle(Palette.muted).frame(minWidth: share == nil ? nil : 62, alignment: .trailing)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .foregroundStyle(Palette.muted).frame(width: 16).accessibilityHidden(true)
                }
                .foregroundStyle(isMuted ? Palette.muted : Palette.ink)
                .frame(minHeight: 44)
            }
            .buttonStyle(BareStyle())
            .accessibilityValue(isExpanded ? String(localized: "desplegado") : String(localized: "contraído"))
        }
        .row()
    }
}
/// Medida sencilla de una fila: el rizo se reserva para lo importante.
struct Share: View {
    @Environment(\.theme) private var theme
    let value: Double
    var isReview = false
    var width: CGFloat = 60
    var body: some View {
        Capsule().fill(isReview ? theme.review : theme.accent).frame(width: max(4, width * min(value, 1)), height: 4).frame(width: width, alignment: .leading).accessibilityHidden(true)
    }
}
extension DisclosureRow where Lead == EmptyView {
    init(title: String, value: String? = nil, isMeasuring: Bool = false, note: RowNote? = nil, isExpanded: Binding<Bool>, @ViewBuilder checkbox: () -> Checkbox) {
        self.init(title: title, value: value, isMeasuring: isMeasuring, note: note, isExpanded: isExpanded, checkbox: checkbox) { EmptyView() }
    }
}
extension DisclosureRow where Checkbox == EmptyView {
    init(title: String, value: String? = nil, isExpanded: Binding<Bool>, @ViewBuilder lead: () -> Lead) {
        self.init(title: title, value: value, isExpanded: isExpanded, checkbox: { EmptyView() }, lead: lead)
    }
}
extension DisclosureRow where Checkbox == EmptyView, Lead == EmptyView {
    init(title: String, value: String? = nil, isMuted: Bool = false, isExpanded: Binding<Bool>) {
        self.init(title: title, value: value, isMuted: isMuted, isExpanded: isExpanded, checkbox: { EmptyView() }, lead: { EmptyView() })
    }
}

/// Un archivo o una carpeta dentro de su grupo.
struct ItemRow: View {
    let name: String
    var detail: String?
    /// El detalle es una advertencia: en tinta y con triángulo.
    var isCaution = false
    var bytes: Int64?
    var isMeasuring = false
    var url: URL?
    /// Sin casilla la fila está bloqueada y lleva un candado.
    var isOn: Binding<Bool>?
    /// Con la lupa siempre a la vista: donde hay que mirar cada uno antes de decidir.
    var showsFinder = false
    /// Bajo su grupo; cero si no lo tiene.
    var indent: CGFloat = 28
    @State private var isHovering = false
    @FocusState private var isFinderFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            if let isOn { Toggle(isOn: isOn) { label } } else {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill").font(.system(size: 11)).frame(width: 14).accessibilityLabel("Bloqueado")
                    label
                }
                .foregroundStyle(Palette.muted)
                .accessibilityElement(children: .combine)
            }
            Group {
                if let url {
                    Button("Mostrar en Finder", systemImage: "magnifyingglass") { reveal(url) }
                        .buttonStyle(IconStyle()).focused($isFinderFocused).help("Mostrar en Finder")
                        // Casi invisible y no oculto, para que el teclado pueda llegar.
                        .opacity(showsFinder || isHovering || isFinderFocused ? 1 : 0.01).accessibilityHidden(true)
                }
            }
            .frame(width: 28)
        }
        .padding(.leading, indent).padding(.vertical, detail?.contains("\n") == true ? 6 : 0).row(minHeight: detail == nil ? 36 : 46)
        .onHover { isHovering = $0 }
        .contextMenu { if let url { Button("Mostrar en Finder") { reveal(url) } } }
        .accessibilityActions { if let url { Button("Mostrar en Finder") { reveal(url) } } }
    }

    private var label: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).lineLimit(1).truncationMode(.middle)
                if let detail {
                    if isCaution { CautionLine(text: detail) } else { Text(detail).lettering(.caption).foregroundStyle(Palette.muted) }
                }
            }
            Spacer(minLength: 0)
            if isMeasuring { ProgressView().controlSize(.mini) } else if let bytes { Text(bytes.asSize).monospacedDigit().foregroundStyle(Palette.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
}
