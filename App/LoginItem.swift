import AppKit
import ServiceManagement
import SwiftUI

/// macOS guarda el ajuste, no Brisa: se lee cada vez por si se cambió en Ajustes del Sistema.
struct LoginToggle: View {
    @State private var status = SMAppService.mainApp.status
    @State private var error: String?

    /// Registrar una copia de compilación dejaría un arranque roto al recompilar.
    private var isInstalled: Bool {
        let folder = Bundle.main.bundleURL.deletingLastPathComponent().path
        return folder == "/Applications" || folder == NSHomeDirectory() + "/Applications"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Abrir al iniciar sesión").font(.headline)
                    Text("Se queda en la barra de menús, sin abrir la ventana.").foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Toggle("Abrir al iniciar sesión", isOn: Binding { status == .enabled || status == .requiresApproval } set: { change($0) })
                    .labelsHidden().toggleStyle(.switch).disabled(!isInstalled)
            }
            if !isInstalled {
                Text("Instala Brisa en Aplicaciones para activarlo.").font(.caption).foregroundStyle(.secondary)
            } else if status == .requiresApproval {
                Button("Falta permitirlo en Ajustes") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(.link).font(.caption)
            } else if let error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in status = SMAppService.mainApp.status }
    }

    private func change(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch { self.error = "macOS no lo ha permitido: \(error.localizedDescription)" }
        status = SMAppService.mainApp.status
    }
}
