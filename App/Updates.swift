import AppKit
import SwiftUI

/// Compartido para que los menús puedan empezar la búsqueda que se ve en Ajustes.
@MainActor @Observable final class Updates {
    static let shared = Updates()
    enum State: Equatable {
        case idle, checking, current, failed
        case available(String), installing(String), notInstalled(String)
    }
    private(set) var state = State.idle
    let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    private var isBusy: Bool {
        switch state {
        case .checking, .installing: true
        default: false
        }
    }
    /// Reabrirse a mitad de una limpieza o de un orden los dejaría a medias.
    var isAppWorking: Bool { AppModel.shared.isWorking || AppModel.shared.isRemovingFolders || OrganizerStore.shared.isWorking }

    /// Solo se llama al pulsar un botón o un menú.
    func check() {
        guard !isBusy else { return }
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

    /// Cambia la app por la nueva y la vuelve a abrir.
    func install(_ version: String) {
        guard !isBusy, !isAppWorking else { return }
        state = .installing(version)
        let app = Bundle.main.bundleURL
        Task {
            do {
                try await UpdateInstaller.live.install(version, over: app)
                while isAppWorking { try await Task.sleep(for: .milliseconds(500)) }
                try reopen(app)
            } catch { state = .notInstalled(version) }
        }
    }

    /// La abre otro proceso cuando esta termina: dos a la vez se disputarían ⌘ Tab y los gestos.
    func reopen(_ app: URL) throws {
        let script = "for i in $(seq 100); do kill -0 $0 2>/dev/null || break; sleep 0.1; done; exec /usr/bin/open \"$1\""
        try Process.run(URL(filePath: "/bin/sh"), arguments: ["-c", script, "\(getpid())", app.path])
        NSApp.terminate(nil)
    }
}

struct UpdatesRow: View {
    private let updates = Updates.shared

    private var line: String {
        switch updates.state {
        case .idle: String(localized: "Solo se conecta a GitHub cuando lo pulsas.")
        case .checking: String(localized: "Buscando…")
        case .current: String(localized: "Tienes la última versión.")
        case .available(let version) where !Bundle.main.isInstalled: String(localized: "La versión \(version) ya se puede descargar.")
        case .available where updates.isAppWorking: String(localized: "Podrás actualizar cuando Brisa termine lo que está haciendo.")
        case .available(let version): String(localized: "La versión \(version) está lista. Brisa se cerrará y se volverá a abrir.")
        case .installing(let version): String(localized: "Instalando la versión \(version)…")
        case .failed: String(localized: "No se ha podido consultar. Prueba otra vez en un rato.")
        case .notInstalled: String(localized: "No se ha podido instalar. Tu versión sigue como estaba.")
        }
    }

    var body: some View {
        SettingRow(String(localized: "Versión \(updates.installed)"), line) {
            switch updates.state {
            case .available(let version) where Bundle.main.isInstalled:
                Button("Actualizar Brisa") { updates.install(version) }.buttonStyle(.primaryPill).disabled(updates.isAppWorking)
            case .available: downloadButton.buttonStyle(.primaryPill)
            case .notInstalled(let version):
                HStack(spacing: 8) {
                    downloadButton.buttonStyle(.pill)
                    Button("Reintentar") { updates.install(version) }.buttonStyle(.pill).disabled(updates.isAppWorking)
                }
            case .checking, .installing: ProgressView().controlSize(.small)
            case .idle, .current, .failed: Button("Buscar actualizaciones") { updates.check() }.buttonStyle(.pill)
            }
        }
        // El resultado cambia lejos del botón: VoiceOver lo dice en voz alta.
        .onChange(of: updates.state) { AccessibilityNotification.Announcement(line).post() }
    }

    private var downloadButton: some View {
        Button("Ver descarga") { NSWorkspace.shared.open(UpdateCheck.downloadPage) }.help("Se abre en el navegador")
    }
}
