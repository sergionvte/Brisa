import AppKit
import ServiceManagement
import SwiftUI

extension Bundle {
    /// En una de las carpetas Aplicaciones, no en la de compilar ni en Descargas.
    var isInstalled: Bool {
        let folder = bundleURL.deletingLastPathComponent().path
        return folder == "/Applications" || folder == NSHomeDirectory() + "/Applications"
    }
}

/// macOS guarda el ajuste, no Brisa: se lee cada vez por si se cambió en Ajustes del Sistema.
struct LoginToggle: View {
    @State private var status = SMAppService.mainApp.status
    @State private var error: String?

    /// Registrar una copia de compilación dejaría un arranque roto al recompilar.
    private var isInstalled: Bool { Bundle.main.isInstalled }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingRow(String(localized: "Abrir al iniciar sesión"), String(localized: "Se queda en la barra de menús, sin abrir la ventana.")) {
                Toggle("Abrir al iniciar sesión", isOn: Binding { status == .enabled || status == .requiresApproval } set: { change($0) })
                    .labelsHidden().toggleStyle(.switch).disabled(!isInstalled)
            }
            Group {
                if !isInstalled {
                    Text("Instala Brisa en Aplicaciones para activarlo.").foregroundStyle(Palette.muted)
                } else if status == .requiresApproval {
                    HStack(spacing: 8) {
                        CautionIcon()
                        Button("Falta permitirlo en Ajustes") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(.pill)
                    }
                } else if let error {
                    HStack(spacing: 8) {
                        CautionIcon()
                        Text(error).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 8).padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in status = SMAppService.mainApp.status }
    }

    private func change(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch { self.error = String(localized: "macOS no lo ha permitido: \(error.localizedDescription)") }
        status = SMAppService.mainApp.status
    }
}
