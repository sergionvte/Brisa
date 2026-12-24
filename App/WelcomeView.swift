import SwiftUI

/// Lo de programar solo aparece si el Mac se usa para eso; se puede cambiar en Ajustes.
enum DeveloperTools {
    static let key = "developerTools"

    /// Se decide una vez, al abrir Brisa por primera vez.
    static func registerDefault() {
        let home = URL.homeDirectory
        let traces = ["/Applications/Xcode.app", home.appending(path: "Developer").path, home.appending(path: "Library/Developer/Xcode").path,
                      home.appending(path: ".npm").path, home.appending(path: ".cargo").path, home.appending(path: ".gradle").path,
                      home.appending(path: ".docker").path, home.appending(path: "go/pkg").path]
        UserDefaults.standard.register(defaults: [key: traces.contains(where: FileManager.default.fileExists)])
    }
    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }
}

struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 26) {
            VStack(spacing: 12) {
                Glyph(icon: .wind, size: 76, isOn: true)
                Text("Te damos la bienvenida a Brisa").headline(32).foregroundStyle(Palette.ink)
                Text("Tu Mac, más ligero y ordenado, sin sustos.").font(.title3).foregroundStyle(Palette.soft)
            }
            VStack(alignment: .leading, spacing: 18) {
                point(.clean, "Recupera espacio", "Brisa encuentra archivos que ya no hacen falta y te explica qué es cada uno.")
                point(.memory, "Libera memoria", "Mira qué apps gastan más y cierra las que no usas.")
                point(.organize, "Ordena tus carpetas", "Reparte Descargas o el Escritorio por tipo de archivo. Si no te gusta, lo deshaces.")
                point(.tools, "Pequeñas utilidades", "Mantén el Mac despierto, invierte el desplazamiento o haz clic central sin botón central.")
                point(.shield, "Tú decides siempre", "Antes de cada cambio ves una lista de lo que va a pasar. Casi todo va a la papelera, así que puedes recuperarlo.")
            }
            .card()
            Button { dismiss() } label: { Text("Empezar").frame(width: 180) }
                .buttonStyle(.primaryPill).controlSize(.extraLarge).keyboardShortcut(.defaultAction)
        }
        .padding(34).frame(width: 560)
        .background { Backdrop(theme: theme) }
    }

    private func point(_ icon: BrisaIcon, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Glyph(icon: icon, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
