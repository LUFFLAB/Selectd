import SwiftUI

enum SwipeAction: CaseIterable {
    case trash, later, keep

    static func threshold(for width: CGFloat) -> CGFloat {
        min(84, max(52, width * 0.19))
    }

    static func resolve(_ delta: CGSize, threshold: CGFloat) -> SwipeAction? {
        let x = abs(delta.width)
        let y = abs(delta.height)
        if -delta.height > 1.2 * x, y >= threshold { return .later }
        guard x > y * 1.2, x >= threshold else { return nil }
        return delta.width < 0 ? .trash : .keep
    }

    var decision: PhotoDecision {
        switch self {
        case .trash: .trashed
        case .keep: .kept
        case .later: .later
        }
    }

    var symbol: String {
        switch self {
        case .keep: "checkmark"
        case .later: "clock.arrow.circlepath"
        case .trash: "trash.fill"
        }
    }

    var title: Text {
        switch self {
        case .keep: Text("keep", tableName: "Swipe")
        case .later: Text("later", tableName: "Swipe")
        case .trash: Text("trash", tableName: "Swipe")
        }
    }

    var color: Color {
        switch self {
        case .keep: .mint
        case .later: .primary
        case .trash: .red
        }
    }
}

enum PhotoSwipe: Equatable {
    case decide(SwipeAction)
    case undo

    static func direction(_ delta: CGSize, ready: Bool, canUndo: Bool) -> Self? {
        if delta.height > abs(delta.width) * 1.2 {
            return canUndo ? .undo : nil
        }
        guard let action = SwipeAction.resolve(delta, threshold: 0), ready || action == .later else { return nil }
        return .decide(action)
    }

    static func release(_ delta: CGSize, projected: CGSize, threshold: CGFloat, ready: Bool, canUndo: Bool) -> Self? {
        guard let direction = direction(delta, ready: ready, canUndo: canUndo) else { return nil }
        let distance = max(abs(delta.width), abs(delta.height))
        let directionChanges = abs(delta.width) > abs(delta.height)
            ? delta.width * projected.width < 0 : delta.height * projected.height < 0
        if directionChanges { return nil }
        if distance >= threshold { return direction }
        guard distance >= 32, max(abs(projected.width), abs(projected.height)) >= threshold * 1.6,
              direction == Self.direction(projected, ready: ready, canUndo: canUndo) else { return nil }
        return direction
    }

    func displacement(_ delta: CGSize) -> CGSize {
        switch self {
        case .undo, .decide(.later): CGSize(width: 0, height: delta.height)
        case .decide: CGSize(width: delta.width, height: delta.height * 0.55)
        }
    }

    struct Page {
        var position: CGSize = .zero
        var scale: CGFloat = 1
        var rotation: CGFloat = 0
        var radius: CGFloat = 0
    }

    static func page(depth: Int, size: CGSize, offset: CGSize) -> Page {
        if depth < 0 {
            let pull = offset.width == 0 ? max(0, offset.height) : 0
            return Page(position: CGSize(width: 0, height: pull - size.height))
        }
        guard offset.width != 0 else {
            if depth == 0 { return Page(position: offset) }
            if offset.height == 0 { return Page() }
            return Page(position: CGSize(width: 0, height: size.height + min(0, offset.height)))
        }

        let distance = abs(offset.width)
        let progress = min(1, distance / max(1, size.width))
        let lift = min(1, distance / SwipeAction.threshold(for: size.width))
        if depth == 0 {
            let angle = (offset.width < 0 ? -1.0 : 1.0) * min(14, progress * 23)
            return Page(position: offset, scale: 1 - 0.065 * lift, rotation: angle, radius: 32 * lift)
        }
        let inset = lift * (1 - progress)
        return Page(scale: 1 - 0.065 * inset, radius: 32 * inset)
    }

    func destination(_ size: CGSize, from drag: CGSize = .zero) -> CGSize {
        switch self {
        case .undo: return CGSize(width: 0, height: size.height)
        case .decide(.later): return CGSize(width: 0, height: -size.height)
        case .decide(let action):
            // Clear the trailing corner even on tall screens at maximum rotation.
            let distance = size.width + size.height * 0.14
            return CGSize(width: action == .trash ? -distance : distance, height: drag.height * 1.5)
        }
    }
}
