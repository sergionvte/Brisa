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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turn = 0.0

    var body: some View {
        VStack(spacing: 26) {
            VStack(spacing: 20) {
                FinishGust(turn: turn)
                Text("Te damos la bienvenida a Brisa").headline(.title).multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: 18) {
                point(.clean, String(localized: "Recupera espacio y memoria"), String(localized: "Quita lo que sobra y cierra lo que no usas."))
                point(.organize, String(localized: "Ordena tus carpetas"), String(localized: "Si no te gusta, lo deshaces."))
                point(.documents, String(localized: "Tú decides"), String(localized: "Antes de limpiar u ordenar, ves la lista de lo que va a pasar y qué no se puede recuperar. Revísala: lo que se borra para siempre no vuelve."))
                point(.shield, String(localized: "Todo ocurre en tu Mac"), String(localized: "Brisa no envía nada a internet. Solo se conecta cuando tú buscas o descargas una versión nueva."))
                point(.notes, String(localized: "Las notas, donde tú quieras"), String(localized: "Se guardan en este Mac. Si eliges verlas en el iPhone, Brisa se las pasa a la app Notas, que puede subirlas a tu iCloud."))
            }
            VStack(spacing: 16) {
                ColumnButton(String(localized: "Empezar")) { dismiss() }.keyboardShortcut(.defaultAction).frame(width: 220)
                Text("Brisa está siempre arriba, en la barra de menús.").foregroundStyle(Palette.muted)
            }
        }
        .padding(.horizontal, 40).padding(.vertical, 28).frame(width: 520)
        .presentationBackground(theme.card)
        .onAppear { FinishGust.advance($turn, isDone: true, reduceMotion: reduceMotion) }
    }

    private func point(_ icon: BrisaIcon, _ title: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            IconView(icon: icon, size: 26).frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lettering(.strong)
                Text(text).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
