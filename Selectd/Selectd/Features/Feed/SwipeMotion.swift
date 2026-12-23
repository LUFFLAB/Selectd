import SwiftUI

/// 손가락 움직임을 결정으로 바꾸는 기준. 처음 정해진 방향은 손을 뗄 때까지 바뀌지 않는다.
enum SwipeMotion {
    enum Axis: Equatable { case horizontal, vertical }
    enum Result: Equatable { case trash, keep, next, previous }

    static let slop: CGFloat = 10

    /// 여러 컷을 펼친 화면에서는 비스듬히 쓸어 내리는 손짓도 선택으로 받는다. 거의 곧게 밀 때만 넘긴다.
    static func axis(for drag: CGSize, onSheet: Bool = false) -> Axis? {
        guard max(abs(drag.width), abs(drag.height)) >= (onSheet ? slop * 1.6 : slop) else { return nil }
        return abs(drag.height) > abs(drag.width) * (onSheet ? 2.4 : 1) ? .vertical : .horizontal
    }

    static func threshold(_ axis: Axis, in size: CGSize) -> CGFloat {
        axis == .horizontal ? min(96, size.width * 0.22) : min(96, size.height * 0.13)
    }

    static func progress(_ drag: CGSize, _ axis: Axis, in size: CGSize) -> CGFloat {
        let distance = axis == .horizontal ? abs(drag.width) : abs(drag.height)
        return min(1, distance / max(1, threshold(axis, in: size)))
    }

    static func result(_ drag: CGSize, predicted: CGSize, axis: Axis, in size: CGSize) -> Result? {
        let moved = axis == .horizontal ? drag.width : drag.height
        let thrown = axis == .horizontal ? predicted.width : predicted.height
        let limit = threshold(axis, in: size)
        // 짧게 튕긴 손짓도 받되, 되돌아오는 중이면 취소로 본다.
        let sameWay = moved * thrown > 0 && abs(thrown) >= abs(moved) * 0.6
        guard sameWay, abs(moved) >= limit || (abs(moved) >= 18 && abs(thrown) >= limit * 2) else { return nil }
        switch axis {
        case .horizontal: return moved < 0 ? .trash : .keep
        case .vertical: return moved < 0 ? .next : .previous
        }
    }
}
