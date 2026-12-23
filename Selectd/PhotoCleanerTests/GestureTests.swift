import Foundation
import Testing
import UIKit
@testable import PhotoCleaner

@Suite("손짓과 배치")
@MainActor
struct GestureTests {
    private let phone = CGSize(width: 402, height: 640)

    @Test("왼쪽은 버리기, 오른쪽은 남기기, 위는 다음, 아래는 이전이다")
    func directions() {
        let result = { (drag: CGSize, axis: SwipeMotion.Axis) in
            SwipeMotion.result(drag, predicted: drag, axis: axis, in: self.phone)
        }
        #expect(result(CGSize(width: -100, height: 20), .horizontal) == .trash)
        #expect(result(CGSize(width: 100, height: 20), .horizontal) == .keep)
        #expect(result(CGSize(width: 20, height: -100), .vertical) == .next)
        #expect(result(CGSize(width: 20, height: 100), .vertical) == .previous)
    }

    @Test("짧게 튕기면 받고, 짧게 끌거나 되돌아오면 취소한다")
    func flicks() {
        let result = { (moved: CGFloat, thrown: CGFloat) in
            SwipeMotion.result(CGSize(width: moved, height: 0), predicted: CGSize(width: thrown, height: 0), axis: .horizontal, in: self.phone)
        }
        #expect(result(-30, -260) == .trash)
        #expect(result(-30, -60) == nil)
        #expect(result(-12, -400) == nil)
        #expect(result(-120, -20) == nil)
        #expect(result(-120, 60) == nil)
    }

    @Test("여러 컷 위에서 비스듬히 쓸면 넘기지 않고 고른다")
    func diagonalSweep() {
        let diagonal = CGSize(width: 17, height: 20)
        #expect(SwipeMotion.axis(for: diagonal) == .vertical)
        #expect(SwipeMotion.axis(for: diagonal, onSheet: true) == .horizontal)
        #expect(SwipeMotion.axis(for: CGSize(width: 4, height: -40), onSheet: true) == .vertical)
        #expect(SwipeMotion.axis(for: CGSize(width: 4, height: 5)) == nil)
    }

    @Test("작은 화면과 큰 화면 모두 30컷이 겹치지 않고 한 화면에 들어간다",
          arguments: [CGSize(width: 375, height: 487), CGSize(width: 402, height: 640), CGSize(width: 440, height: 700)])
    func sheetFits(size: CGSize) {
        for count in 1...30 {
            for aspect in [0.46, 0.75, 1, 1.5] as [CGFloat] {
                let layout = SheetLayout(count: count, aspect: aspect, in: size)
                #expect(layout.frames.count == count)
                #expect(layout.frames.allSatisfy { CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5).contains($0) })
                for (a, b) in zip(layout.frames, layout.frames.dropFirst()) {
                    #expect(a.intersection(b).width * a.intersection(b).height < 0.5)
                }
                #expect(layout.frames.allSatisfy { min($0.width, $0.height) >= 44 } || aspect == 0.46)
            }
        }
    }

    @Test("쓸던 손가락을 되돌리면 표시도 되돌리고, 표시된 컷에서 시작하면 지운다")
    func sweep() {
        let ids = ["a", "b", "c", "d", "e"]
        let add = CutSweep(start: 1, initial: ["a"])
        #expect(add.marks(through: 3, in: ids) == ["a", "b", "c", "d"])
        #expect(add.marks(through: 1, in: ids) == ["a", "b"])
        let remove = CutSweep(start: 3, initial: Set(ids))
        #expect(remove.marks(through: 1, in: ids) == ["a", "e"])
        #expect(remove.marks(through: 9, in: ids) == Set(ids))
    }

    @Test("원본 비율 그대로 들어가고 화면 밖으로 잘리지 않는다", arguments: [0.46, 0.75, 1, 1.33, 2.2])
    func wholePhoto(aspect: Double) {
        let rect = Shot(id: "a", date: nil, aspect: aspect).rect(in: phone)
        #expect(CGRect(origin: .zero, size: phone).insetBy(dx: -0.5, dy: -0.5).contains(rect))
        #expect(abs(rect.width / rect.height - aspect) < 0.01)
    }

    @Test("도구 막대를 제외한 사진 영역의 가장자리에서만 자동으로 스크롤한다")
    func selectionScrollSpeed() {
        let track = PhotoRangeScroll(size: CGSize(width: 402, height: 750),
                                     insets: UIEdgeInsets(top: 44, left: 0, bottom: 90, right: 0),
                                     contentHeight: 3000)
        #expect(track.speed(at: 360) == 0)
        #expect(track.speed(at: 80) < 0)
        #expect(track.speed(at: 44) < track.speed(at: 80))
        #expect(track.speed(at: 624) > 0)
        #expect(track.speed(at: 660) > track.speed(at: 624))
        #expect(track.speed(at: 780) == track.speed(at: 660))
    }

    @Test("손가락을 멈춰도 선택이 이어지고 첫 줄과 마지막 줄에서 멈춘다")
    func selectionScrollLimits() {
        let track = PhotoRangeScroll(size: CGSize(width: 402, height: 750),
                                     insets: UIEdgeInsets(top: 44, left: 0, bottom: 90, right: 0),
                                     contentHeight: 3000)
        let step = 1.0 / 60
        let once = track.offset(from: 120, fingerY: 660, elapsed: step)
        #expect(once > 120)
        #expect(track.offset(from: once, fingerY: 360, elapsed: step) == once)
        #expect(track.offset(from: -40, fingerY: 44, elapsed: step) == -44)
        #expect(track.offset(from: 2335, fingerY: 660, elapsed: step) == 2340)
        let short = PhotoRangeScroll(size: CGSize(width: 390, height: 640), insets: .zero, contentHeight: 130)
        #expect(short.offset(from: 0, fingerY: 640, elapsed: step) == 0)
    }
}
