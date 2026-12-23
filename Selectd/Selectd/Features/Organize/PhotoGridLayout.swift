import SwiftUI

nonisolated struct PhotoGridLayout {
    static let gap: CGFloat = 3
    static let expandedScale: CGFloat = 2.35
    let columns: Int
    let pitch: CGFloat
    let leading: Int
    let before: Int
    let top: CGFloat
    let bottom: CGFloat
    let initialOffset: CGFloat

    var side: CGFloat { pitch - Self.gap }

    static func columns(for width: CGFloat, centered: Bool) -> Int {
        let count = max(3, Int(width / 104))
        return centered && count.isMultiple(of: 2) ? count - 1 : count
    }

    static func side(for width: CGFloat) -> CGFloat {
        (width + gap) / CGFloat(columns(for: width, centered: true)) - gap
    }

    static func crop(_ card: CGSize, image: CGSize, fit: Bool, side: CGFloat, progress: CGFloat)
        -> (size: CGSize, scale: CGFloat) {
        guard progress > 0, image.width > 0, image.height > 0 else { return (card, 1) }
        let x = card.width / image.width
        let y = card.height / image.height
        let start = fit ? min(x, y) : max(x, y)
        guard start > 0 else { return (card, 1) }
        let end = side / min(image.width, image.height)
        let size = CGSize(width: card.width + (side - card.width) * progress,
                          height: card.height + (side - card.height) * progress)
        return (size, 1 + (end / start - 1) * progress)
    }

    init(viewport: CGSize, count: Int, centerY: CGFloat?) {
        columns = Self.columns(for: viewport.width, centered: centerY != nil)
        pitch = (viewport.width + Self.gap) / CGFloat(columns)
        guard let centerY, count > 0 else {
            before = 0
            leading = 0
            top = 0
            bottom = 0
            initialOffset = 0
            return
        }

        let halfSide = (pitch - Self.gap) / 2
        let row = min(count / (2 * columns), max(0, Int(((centerY - halfSide) / pitch).rounded())))
        let slot = row * columns + columns / 2
        before = min(slot, (count - 1) / 2)
        leading = slot - before
        let inset = centerY - halfSide - CGFloat(row) * pitch
        top = max(0, inset)
        initialOffset = max(0, -inset)
        let rows = (leading + count + columns - 1) / columns
        let height = top + CGFloat(rows) * pitch - Self.gap
        bottom = max(0, viewport.height + initialOffset - height)
    }

    func centered<Element>(_ items: [Element]) -> [Element] {
        guard before > 0 else { return items }
        return Array(items.suffix(before) + items.dropLast(before))
    }
}
