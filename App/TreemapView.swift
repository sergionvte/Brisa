import SwiftUI

struct TreemapView: View {
    @Environment(AppModel.self) private var model
    private static let limit = 30

    var body: some View {
        let items = Array(model.items.filter { $0.bytes > 0 }.prefix(Self.limit))
        GeometryReader { proxy in
            let rects = Treemap.layout(items.map { Double($0.bytes) }, in: CGRect(origin: .zero, size: proxy.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(items, rects)), id: \.0.id) { item, rect in
                    block(item, rect)
                        .frame(width: max(0, rect.width - 4), height: max(0, rect.height - 4))
                        .offset(x: rect.minX + 2, y: rect.minY + 2)
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: items.map(\.id))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mapa de lo que ocupa espacio")
    }

    private func block(_ item: CleanupItem, _ rect: CGRect) -> some View {
        let isSelected = model.selection.contains(item.id)
        return Button {
            if isSelected { model.selection.remove(item.id) } else { model.selection.insert(item.id) }
        } label: {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(item.category.color.mix(with: .white, by: 0.28).opacity(isSelected ? 1 : 0.28))
                .overlay(alignment: .topLeading) {
                    if rect.width > 74 && rect.height > 40 {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).font(.callout.weight(.semibold)).lineLimit(1)
                            Text(item.bytes.asSize).font(.caption).monospacedDigit().lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? AnyShapeStyle(.black.opacity(0.85)) : AnyShapeStyle(.primary))
                        .padding(8)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if rect.width > 40 && rect.height > 40, isSelected || item.blockedReason != nil {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "lock.fill")
                            .foregroundStyle(isSelected ? AnyShapeStyle(.black.opacity(0.85)) : AnyShapeStyle(.secondary)).padding(7)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(item.blockedReason != nil)
        .help("\(item.name), \(item.bytes.asSize). \(item.blockedReason ?? item.category.title)")
        .accessibilityLabel("\(item.name), \(item.category.title), \(item.bytes.asSize)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
