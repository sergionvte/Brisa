import SwiftUI

/// La columna de al lado: titular, lo que cuenta y, siempre abajo, qué hacer.
struct SideColumn<Content: View, Footer: View>: View {
    let title: String
    /// Al contar cómo acabó algo, el resultado ya es el titular.
    var showsTitle = true
    var isWorking = false
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                if showsTitle { Text(title).headline(.section) }
                Spacer(minLength: 0)
                if isWorking { ProgressView().controlSize(.small) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { content }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize).frame(maxHeight: .infinity)
            footer
        }
        .sideColumn(title)
    }
}

/// Un nombre y su cifra.
struct ColumnLine: View {
    let label: String
    let value: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(value).lettering(.strong).monospacedDigit().fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Lo que conviene leer antes de seguir.
struct ColumnBox<Content: View>: View {
    var isDanger = false
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }.fixedSize(horizontal: false, vertical: true)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(isDanger ? Palette.dangerFill : Palette.cautionFill, in: .rect(cornerRadius: 12, style: .continuous))
    }
}

/// Nombres, con su motivo si se sabe.
struct FailureList: View {
    let failures: [CleanupReport.Failure]
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 8) {
            ForEach(Array(failures.enumerated()), id: \.offset) { _, failure in
                VStack(alignment: .leading, spacing: 1) {
                    Text(failure.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle).help(failure.name)
                    if !failure.message.isEmpty { Text(failure.message).lettering(.caption) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Cómo acabó: la ráfaga, si salió algo, y lo que se cuenta debajo. Se anuncia a VoiceOver al aparecer.
struct ColumnResult<Details: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    var hasGust = true
    @ViewBuilder let details: Details
    @State private var turn = 0.0

    var body: some View {
        VStack(spacing: 6) {
            if hasGust { FinishGust(turn: turn).padding(.bottom, 14) }
            Text(title).lettering(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            details.foregroundStyle(Palette.muted)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 36).padding(.bottom, 12)
        .onAppear {
            FinishGust.advance($turn, isDone: true, reduceMotion: reduceMotion)
            AccessibilityNotification.Announcement(title).post()
        }
    }
}

/// Botón del pie, a todo el ancho.
struct ColumnButton: View {
    let title: String
    var kind = PillStyle.Kind.primary
    let action: () -> Void
    init(_ title: String, _ kind: PillStyle.Kind = .primary, action: @escaping () -> Void) { (self.title, self.kind, self.action) = (title, kind, action) }
    var body: some View { Button(action: action) { Text(title).frame(maxWidth: .infinity) }.buttonStyle(PillStyle(kind: kind)).controlSize(.large) }
}

/// Lo que ocupa el pie cuando todavía no hay nada que hacer: el mismo alto que un botón.
struct ColumnHint: View {
    let text: String
    var body: some View { Text(text).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, minHeight: 36) }
}
