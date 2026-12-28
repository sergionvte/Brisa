import SwiftUI

/// Las apps que más merece la pena cerrar. Es la única página que hace leer la lista de apps.
struct MenuMemoryPage: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.openInBrisa) private var open

    var body: some View {
        VStack(spacing: 12) {
            MenuPageBar(title: String(localized: "Memoria")) { MenuPanel.shared.showsApps = false }
            PressureHeading(pressure: monitor.pressure).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
            HeldApps(isMenu: true) { shown in
                ScrollView {
                    VStack(spacing: 0) {
                        if shown.isReady {
                            section(String(localized: "Sin usar hace más de 30 min"), shown.idle, shown)
                            section(String(localized: "Las que más ocupan"), shown.rest, shown)
                        } else { LoadingApps().frame(maxWidth: .infinity, minHeight: 52) }
                    }
                    .padding(6)
                }
                .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity).menuListCard()
            }
            Button {
                UserDefaults.standard.set(AppsTab.open.rawValue, forKey: "appsTab")
                open(.apps)
            } label: { Text("Ver todas las apps").frame(maxWidth: .infinity) }
            .buttonStyle(.pill).controlSize(.large).help("Se abre en Brisa")
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [AppItem], _ shown: ShownApps) -> some View {
        if !items.isEmpty {
            Text(title).lettering(.caption).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 2)
            ForEach(items) { MenuAppRow(item: $0, shown: shown) }
        }
    }
}

private struct MenuAppRow: View {
    let item: AppItem
    let shown: ShownApps

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: item.app.icon).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(item.app.name).lettering(.strong)
                    Spacer(minLength: 0)
                    if !item.isClosed { Text(item.app.bytes.asMemory).monospacedDigit().foregroundStyle(Palette.muted) }
                }
                .lineLimit(1)
                if item.isStubborn { Text("Sigue abierta. Quizá te pide que guardes.").lettering(.caption).fixedSize(horizontal: false, vertical: true) }
            }
            .accessibilityElement(children: .combine).spoken(item, in: shown)
            QuitButton(item: item).fixedSize().holds(item, in: shown)
        }
        // Alto fijo, también con el aviso: las de debajo no se mueven.
        .padding(.horizontal, 8).frame(height: 52)
    }
}
