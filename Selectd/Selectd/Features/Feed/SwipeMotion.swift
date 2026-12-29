import SwiftUI

/// 손가락 움직임을 결정으로 바꾸는 기준
enum SwipeMotion {
    static let slop: CGFloat = 10

    /// 사진은 어느 쪽으로든 손을 따라온다. 위아래로는 아무 일도 하지 않고 돌아온다.
    static func moves(_ drag: CGSize) -> Bool { max(abs(drag.width), abs(drag.height)) >= slop }

    static func threshold(in size: CGSize) -> CGFloat { min(96, size.width * 0.22) }

    static func progress(_ drag: CGSize, in size: CGSize) -> CGFloat {
        min(1, abs(drag.width) / max(1, threshold(in: size)))
    }

    /// 짧게 튕긴 손짓도 받되, 되돌아오는 중이거나 위아래로 치우쳤으면 취소로 본다.
    static func result(_ drag: CGSize, predicted: CGSize, in size: CGSize) -> PhotoDecision? {
        let limit = threshold(in: size)
        let (moved, thrown) = (drag.width, predicted.width)
        guard abs(moved) >= abs(drag.height), moved * thrown > 0, abs(thrown) >= abs(moved) * 0.6,
              abs(moved) >= limit || (abs(moved) >= 18 && abs(thrown) >= limit * 2) else { return nil }
        return moved < 0 ? .trashed : .kept
    }

    /// 사진 위쪽을 잡고 밀면 미는 쪽으로, 아래쪽을 잡고 밀면 반대쪽으로 기운다.
    static func tilt(_ x: CGFloat, anchor: UnitPoint, in size: CGSize) -> Angle {
        let lever = 1 - 2 * anchor.y
        let grip = lever >= 0 ? max(0.55, lever) : min(-0.55, lever)
        return .degrees(13 * grip * tanh(1.7 * x / max(1, size.width)))
    }

    /// 넘기는 사진에 스미는 색의 진하기. 민 거리로만 정하므로 손을 놓는 순간에도 튀지 않는다.
    static func tint(_ x: CGFloat, in size: CGSize) -> CGFloat {
        let t = min(1, abs(x) / max(1, size.width * 0.28))
        return t * t * (3 - 2 * t)
    }

    /// 휴지통이나 체크의 가로 가운데. 화면 가장자리에 머물다가 나가는 사진의 뒤쪽 끝에 걸려 함께 나가므로 다음 사진 위에 놓이지 않는다.
    static func sign(_ x: CGFloat, photo: CGRect, in size: CGSize) -> CGFloat {
        let inset: CGFloat = 44
        return x < 0 ? min(inset, photo.maxX + x - inset) : max(size.width - inset, photo.minX + x + inset)
    }
}
