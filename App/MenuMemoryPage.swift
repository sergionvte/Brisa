import SwiftUI

/// Las apps que más merece la pena cerrar. Es la única página que hace leer la lista de apps.
struct MenuMemoryPage: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.openInBrisa) private var open
    /// Con el puntero o el foco en la lista no se mueve nada, para que ninguna app cambie de sitio justo al ir a cerrarla:
    /// ni siquiera desaparece la que ya se cerró.
    @State private var frozen: (picks: MenuApps<pid_t>, apps: [AppUsage])?
    @State private var isPointing = false
    @FocusState private var focused: pid_t?
    @AccessibilityFocusState private var spoken: pid_t?

    private var candidates: [AppUsage] { monitor.apps.filter { !$0.isProtected } }

    var body: some View {
        let live = candidates, picks = frozen?.picks ?? MenuApps(live.map { .init(id: $0.id, isIdle: $0.isIdle) })
        VStack(spacing: 12) {
            MenuPageBar(title: String(localized: "Memoria")) { MenuPanel.shared.showsApps = false }
            PressureHeading(pressure: monitor.pressure).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
            ScrollView {
                VStack(spacing: 0) {
                    if !monitor.appsAreFresh {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Mirando tus apps…").foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                    } else {
                        section(String(localized: "Sin usar hace más de 30 min"), picks.idle, live)
                        section(String(localized: "Las que más ocupan"), picks.heaviest, live)
                    }
                }
                .padding(6)
            }
            .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity)
            .menuListCard().onHover { isPointing = $0 }
            Button {
                UserDefaults.standard.set(AppsTab.open.rawValue, forKey: "appsTab")
                open(.apps)
            } label: { Text("Ver todas las apps").frame(maxWidth: .infinity) }
            .buttonStyle(.pill).controlSize(.large).help("Se abre en Brisa")
        }
        // Solo con la lista recién leída: si no, se congelaría la de la última vez.
        .onChange(of: (isPointing || focused != nil || spoken != nil) && monitor.appsAreFresh && !picks.isEmpty) { _, isHeld in
            frozen = isHeld ? (picks, live) : nil
        }
    }

    @ViewBuilder private func section(_ title: String, _ ids: [pid_t], _ live: [AppUsage]) -> some View {
        if !ids.isEmpty {
            Text(title).lettering(.caption).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 2)
            ForEach(ids, id: \.self) { id in
                let current = live.first { $0.id == id }
                if let app = current ?? frozen?.apps.first(where: { $0.id == id }) {
                    MenuAppRow(app: app, isClosed: current == nil, isStubborn: monitor.stubborn.contains(id))
                        .focused($focused, equals: id).accessibilityFocused($spoken, equals: id)
                }
            }
        }
    }
}

private struct MenuAppRow: View {
    let app: AppUsage
    let isClosed: Bool
    let isStubborn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(app.name).lettering(.strong)
                    Spacer(minLength: 0)
                    if !isClosed { Text(app.bytes.asMemory).monospacedDigit().foregroundStyle(Palette.muted) }
                }
                .lineLimit(1)
                if isStubborn && !isClosed {
                    Text("Sigue abierta. Quizá te pide que guardes.").lettering(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            Button(isClosed ? String(localized: "Cerrada") : String(localized: "Cerrar")) { Monitor.shared.quit(app) }
                .buttonStyle(.pill).fixedSize().disabled(isClosed)
                .help("Cerrar \(app.name)").accessibilityLabel(isClosed ? "\(app.name). \(String(localized: "Cerrada"))" : String(localized: "Cerrar \(app.name)"))
        }
        // Alto fijo, también con el aviso: las de debajo no se mueven.
        .padding(.horizontal, 8).frame(height: 52)
    }
}
