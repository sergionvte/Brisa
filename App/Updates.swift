import AppKit
import SwiftUI

/// Compartido para que los menús puedan empezar la búsqueda que se ve en Ajustes.
@MainActor @Observable final class Updates {
    static let shared = Updates()
    enum State: Equatable { case idle, checking, current, available(String), failed }
    private(set) var state = State.idle
    let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    /// Solo se llama al pulsar un botón o un menú.
    func check() {
        guard state != .checking else { return }
        state = .checking
        Task {
            do {
                switch try await UpdateCheck.live(installed: installed) {
                case .current: state = .current
                case .available(let version): state = .available(version)
                }
            } catch { state = .failed }
        }
    }
}

struct UpdatesRow: View {
    private let updates = Updates.shared

    private var line: String {
        switch updates.state {
        case .idle: String(localized: "Solo se conecta a GitHub cuando lo pulsas.")
        case .checking: String(localized: "Buscando…")
        case .current: String(localized: "Tienes la última versión.")
        case .available(let version): String(localized: "La versión \(version) ya se puede descargar.")
        case .failed: String(localized: "No se ha podido consultar. Prueba otra vez en un rato.")
        }
    }

    var body: some View {
        SettingRow(String(localized: "Versión \(updates.installed)"), line) {
            if case .available = updates.state {
                Button("Ver descarga") { NSWorkspace.shared.open(UpdateCheck.downloadPage) }
                    .buttonStyle(.primaryPill).help("Se abre en el navegador")
            } else {
                Button("Buscar actualizaciones") { updates.check() }.buttonStyle(.pill).disabled(updates.state == .checking)
            }
        }
        // El resultado cambia lejos del botón: VoiceOver lo dice en voz alta.
        .onChange(of: updates.state) { AccessibilityNotification.Announcement(line).post() }
    }
}
