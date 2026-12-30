import SwiftUI

/// Cómo está el Mac; en la columna, qué pasaría al limpiar.
struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("cleanTab") private var cleanTab = CleanTab.system
    @AppStorage("appsTab") private var appsTab = AppsTab.open
    @Binding var section: AppSection

    var body: some View {
        let offer = Offer(model)
        HStack(spacing: 0) {
            Page(spacing: 20) {
                headline(offer)
            } content: {
                VStack(alignment: .leading, spacing: 34) {
                    VStack(alignment: .leading, spacing: 10) {
                        DiskLine()
                        if let title = link(offer) { more(title) { openClean(showsReview: model.split.review.bytes > 0) } }
                    }
                    folders
                    StatusBlock {
                        appsTab = .open
                        section = .apps
                    }
                }
            }
            HomeColumn(offer: offer) {
                if offer == .safe { model.selectSuggested() }
                openClean(showsReview: offer == .review)
            }
        }
    }

    private func headline(_ offer: Offer) -> some View {
        let (title, line) = switch offer {
        case .looking: (String(localized: "Mirando tu Mac…"), String(localized: "Solo mira, no toca nada."))
        case .safe: (String(localized: "Puedes liberar \(model.suggestedBytes.asSize)"), String(localized: "Son archivos que tu Mac ya no necesita."))
        case .review: (String(localized: "Puedes liberar hasta \(model.split.review.bytes.asSize)"), String(localized: "Tú eliges qué se borra."))
        case .upToDate: (String(localized: "Tu Mac está al día"), String(localized: "No hay nada importante que limpiar."))
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                Text(title).headline(.display)
                Spacer(minLength: 0)
                HeaderTools(isDisabled: model.isWorking) { Task { await model.scan() } }.padding(.top, 6)
            }
            HStack(spacing: 8) {
                Text(line).foregroundStyle(Palette.muted)
                if model.isWorking { ProgressView().controlSize(.small) }
            }
            .frame(minHeight: 18)
        }
    }

    /// Lo que no está ya en el titular ni en la columna.
    private func link(_ offer: Offer) -> String? {
        let others = model.split.review.bytes
        return switch offer {
        case .looking, .review: nil
        case .safe, .upToDate: others > 0 ? String(localized: "Hay otros \(others.asSize) que puedes revisar") : String(localized: "Ver detalles")
        }
    }

    private var folders: some View {
        VStack(alignment: .leading, spacing: 10) {
            FoldersTitle()
            HStack(spacing: 10) {
                ForEach(KnownFolder.quick) { folder in
                    FolderButton(folder: folder, size: .home) {
                        folder.chooseInWindow()
                        section = .organize
                    }
                }
            }
            .disabled(OrganizerStore.shared.isWorking)
        }
    }

    private func more(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).monospacedDigit()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Palette.muted)
        }
        .buttonStyle(BareStyle())
    }

    /// Con `showsReview`, Limpiar se abre en «Revísalo antes».
    private func openClean(showsReview: Bool) {
        model.opensReview = showsReview
        cleanTab = .system
        section = .clean
    }
}

/// Qué ofrece Inicio. `review`: poco que limpiar sin pensar, pero mucho que quizá sobre.
private enum Offer {
    case looking, safe, review, upToDate

    @MainActor init(_ model: AppModel) {
        self = !model.hasScanned ? .looking : model.isWorthCleaning ? .safe : model.split.review.bytes >= 1_000_000_000 ? .review : .upToDate
    }
}

/// Lo que se limpiaría, por partes, y su único botón. Aquí no se borra nada: lleva a Limpiar.
private struct HomeColumn: View {
    @Environment(AppModel.self) private var model
    let offer: Offer
    let open: () -> Void

    var body: some View {
        // Lo que hay que mirar no va a pasar hasta que alguien lo elija.
        let title = offer == .review ? String(localized: "Por revisar") : String(localized: "Qué va a pasar")
        let parts = offer == .safe ? parts(model.split.ready) : offer == .review ? parts(model.split.review) : []
        VStack(alignment: .leading, spacing: 16) {
            Text(title).headline(.section)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if offer == .safe { FreeAfter(freed: model.suggestedBytes) }
                    if offer == .upToDate { Text("Nada pendiente.").foregroundStyle(Palette.muted) }
                    ForEach(parts, id: \.category) { part in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(part.category.title).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                Text(part.bytes.asSize).lettering(.strong).fixedSize()
                            }
                            Share(value: Double(part.bytes) / Double(max(parts.first?.bytes ?? 1, 1)), isReview: offer == .review, width: 216)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity)
            if !parts.isEmpty {
                Text("Nada se borra hasta que lo revises.").foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Button(action: open) { Text(offer == .safe ? String(localized: "Revisar") : String(localized: "Elegir qué borrar")).frame(maxWidth: .infinity) }
                    .buttonStyle(.primaryPill).disabled(model.isWorking)
            }
        }
        .sideColumn(title)
    }

    /// De mayor a menor: la primera marca la escala.
    private func parts(_ items: [CleanupItem]) -> [(category: CleanupCategory, bytes: Int64)] {
        Dictionary(grouping: items, by: \.category).map { ($0.key, $0.value.bytes) }.sorted { $0.1 > $1.1 }
    }
}

private struct FreeAfter: View {
    @Environment(Monitor.self) private var monitor
    let freed: Int64
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Quedarán libres").foregroundStyle(Palette.muted)
            Text(min(monitor.disk.free + freed, monitor.disk.total).asSize).headline(.title)
        }
        .accessibilityElement(children: .combine)
    }
}

/// El disco: la racha llega hasta lo ocupado.
private struct DiskLine: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        let disk = monitor.disk, free = disk.free.asSize
        VStack(spacing: 8) {
            GustMeter(value: min(max(disk.fraction, 0), 1), lineWidth: 10, radius: 14)
            HStack(spacing: 8) {
                Text("Ocupado").foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
                Text("\(free) libres").lettering(.strong)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(String(localized: "\(free) libres")), \(String(localized: "Disco ocupado: \(disk.fraction.asPercent)").uncapitalized)")
    }
}

/// Memoria y procesador. Cada medidor es una vista aparte: al cambiar un número solo se redibuja él.
private struct StatusBlock: View {
    let showApps: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                PressureTitle()
                Spacer(minLength: 0)
                Button("Ver apps", action: showApps).buttonStyle(.pill)
            }
            HStack(spacing: 24) {
                MemoryLine()
                CPULine()
            }
        }
    }
}

private struct PressureTitle: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        let pressure = monitor.pressure
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                if pressure.isTight { CautionIcon(size: 15) }
                Text(pressure.headline).headline(.section)
            }
            Text(pressure.advice).foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MemoryLine: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { LiveLine(value: monitor.memory.fraction, name: String(localized: "Memoria")) }
}
private struct CPULine: View {
    @Environment(Monitor.self) private var monitor
    var body: some View { LiveLine(value: monitor.cpu, name: String(localized: "Procesador")) }
}

/// Cambia de 1 % en 1 % y sin animarse. Alto fijo: medirlo en cada lectura gastaría procesador.
private struct LiveLine: View {
    let value: Double
    let name: String
    var body: some View {
        let percent = value.asPercent
        VStack(alignment: .leading, spacing: 6) {
            GustMeter(value: min(max((value * 100).rounded() / 100, 0), 1), lineWidth: 6, radius: 8)
            HStack(spacing: 5) {
                Text(percent).lettering(.strong)
                Text(name).foregroundStyle(Palette.muted)
            }
            .lineLimit(1).frame(height: 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(percent)")
    }
}
