import CoreGraphics

/// Mapa de bloques "squarified": áreas proporcionales y bloques lo más cuadrados posible.
/// Espera los valores de mayor a menor.
enum Treemap {
    static func layout(_ values: [Double], in bounds: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, bounds.width > 0, bounds.height > 0 else { return values.map { _ in .zero } }
        let areas = values.map { CGFloat($0 / total) * bounds.width * bounds.height }
        var rects: [CGRect] = []
        var free = bounds
        var start = 0

        while start < areas.count {
            let side = min(free.width, free.height)
            var end = start + 1
            var sum = areas[start]
            var worst = ratio(areas[start...start], sum: sum, side: side)
            while end < areas.count {
                let candidate = ratio(areas[start...end], sum: sum + areas[end], side: side)
                guard candidate <= worst else { break }
                worst = candidate
                sum += areas[end]
                end += 1
            }
            let thickness = side > 0 ? sum / side : 0
            let vertical = free.width >= free.height
            var offset: CGFloat = 0
            for area in areas[start..<end] {
                let length = thickness > 0 ? area / thickness : 0
                rects.append(vertical
                    ? CGRect(x: free.minX, y: free.minY + offset, width: thickness, height: length)
                    : CGRect(x: free.minX + offset, y: free.minY, width: length, height: thickness))
                offset += length
            }
            free = vertical
                ? CGRect(x: free.minX + thickness, y: free.minY, width: max(0, free.width - thickness), height: free.height)
                : CGRect(x: free.minX, y: free.minY + thickness, width: free.width, height: max(0, free.height - thickness))
            start = end
        }
        return rects
    }

    private static func ratio(_ row: ArraySlice<CGFloat>, sum: CGFloat, side: CGFloat) -> CGFloat {
        guard let largest = row.max(), let smallest = row.min(), smallest > 0, sum > 0, side > 0 else { return .infinity }
        let side2 = side * side, sum2 = sum * sum
        return max(side2 * largest / sum2, sum2 / (side2 * smallest))
    }
}
