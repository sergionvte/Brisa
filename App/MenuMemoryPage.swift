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
                let largest = Double((shown.idle + shown.rest).map(\.app.bytes).max() ?? 1)
                ScrollView {
                    VStack(spacing: 0) {
                        if shown.isReady {
                            section(String(localized: "Sin usar hace más de 30 min"), shown.idle, shown, largest, isIdle: true)
                            section(String(localized: "Las que más ocupan"), shown.rest, shown, largest)
                        } else { LoadingApps().frame(maxWidth: .infinity, minHeight: 52) }
                    }
                }
                .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity)
            }
            Button {
                UserDefaults.standard.set(AppsTab.open.rawValue, forKey: "appsTab")
                open(.apps)
            } label: { Text("Ver todas las apps").frame(maxWidth: .infinity) }
            .buttonStyle(.pill).controlSize(.large).help("Se abre en Brisa")
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [AppItem], _ shown: ShownApps, _ largest: Double, isIdle: Bool = false) -> some View {
        if !items.isEmpty {
            Text(title).lettering(.strong).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.top, 8).padding(.bottom, 2)
            ForEach(items) { MenuAppRow(item: $0, shown: shown, share: Double($0.app.bytes) / largest, isIdle: isIdle).leaves($0) }
        }
    }
}

private struct MenuAppRow: View {
    let item: AppItem
    let shown: ShownApps
    let share: Double
    let isIdle: Bool

    var body: some View {
        // Alto fijo, también con el aviso: las de debajo no se mueven.
        LeavingRow(item: item, shown: shown, height: 52) {
            HStack(spacing: 10) {
                Image(nsImage: item.app.icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: item.isStubborn ? 1 : 5) {
                    HStack(spacing: 5) {
                        Text(item.app.name).lettering(.strong)
                        Text(item.app.bytes.asMemory).monospacedDigit().foregroundStyle(Palette.soft).fixedSize()
                    }
                    .lineLimit(1)
                    if item.isStubborn { Text("Sigue abierta. Quizá te pide que guardes.").lettering(.caption).fixedSize(horizontal: false, vertical: true) }
                    else { Share(value: share, isReview: isIdle, width: 170) }
                }
                .accessibilityElement(children: .combine).spoken(item, in: shown).layoutPriority(1)
                Spacer(minLength: 0)
                QuitButton(item: item).fixedSize().holds(item, in: shown)
            }
            .padding(.horizontal, 4).frame(height: 52)
        }
    }
}
