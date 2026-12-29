import Photos
import SwiftUI
import Testing
@testable import PhotoCleaner

@Suite("손짓과 배치")
@MainActor
struct GestureTests {
    private let phone = CGSize(width: 402, height: 640)

    @Test("격자 뒤에서 받은 사진은 정리 화면을 다시 열기 전까지 버릴 수 없다",
          .enabled(if: PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized))
    func coveredStage() async throws {
        let photos = PhotoLibraryService()
        await photos.load()
        let id = try #require(photos.assets.values.first { $0.mediaType == .image }?.localIdentifier)
        let box = Sandbox()
        let model = FeedModel(decisions: box.open(), seen: photos.seen, defaults: box.defaults)
        model.update(RollIndex([Shot(id: id, date: .now)]))
        let stage = { FeedStage(model: model, active: $0, comeback: nil, onPinch: {}).environment(photos) }
        let host = UIHostingController(rootView: stage(false))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        for _ in 0..<40 where photos.cached(id, .full)?.exact != true { try await Task.sleep(for: .milliseconds(100)) }
        try #require(photos.cached(id, .full)?.exact == true)
        try #require(!model.trash())
        host.rootView = stage(true)
        for _ in 0..<40 where photos.seen.photo(id) == nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(model.trash())
    }

    @Test("왼쪽은 버리기, 오른쪽은 남기기이고 위아래로 치우치면 아무것도 정하지 않는다")
    func directions() {
        let result = { (drag: CGSize) in SwipeMotion.result(drag, predicted: drag, in: self.phone) }
        #expect(result(CGSize(width: -100, height: 60)) == .trashed)
        #expect(result(CGSize(width: 100, height: -60)) == .kept)
        #expect(result(CGSize(width: 100, height: -260)) == nil)
        #expect(result(CGSize(width: 0, height: -300)) == nil)
        #expect(result(CGSize(width: -120, height: 150)) == nil)
        #expect(result(CGSize(width: -100, height: 110)) == nil)
    }

    @Test("손이 조금만 떨린 것은 탭으로 보고, 어느 쪽으로든 밀면 사진이 따라온다")
    func moves() {
        #expect(!SwipeMotion.moves(CGSize(width: 4, height: 5)))
        #expect(SwipeMotion.moves(CGSize(width: 5, height: 30)))
        #expect(SwipeMotion.moves(CGSize(width: -20, height: 3)))
    }

    @Test("사진 위쪽을 잡으면 미는 쪽으로, 아래쪽을 잡으면 반대쪽으로 기운다")
    func tilt() {
        let top = SwipeMotion.tilt(120, anchor: UnitPoint(x: 0.5, y: 0.1), in: phone).degrees
        #expect(top > 3 && top < 13)
        #expect(SwipeMotion.tilt(-120, anchor: UnitPoint(x: 0.5, y: 0.1), in: phone).degrees == -top)
        #expect(SwipeMotion.tilt(120, anchor: UnitPoint(x: 0.5, y: 0.9), in: phone).degrees < 0)
    }

    @Test("사진에 스미는 색은 민 거리만큼 서서히 진해지고 좌우가 같다")
    func tint() {
        let steps = Array(stride(from: 0, through: phone.width, by: 1))
        let levels = steps.map { SwipeMotion.tint($0, in: phone) }
        #expect(levels.first == 0)
        #expect(levels.last == 1)
        #expect(zip(levels, levels.dropFirst()).allSatisfy { (0...0.02).contains($1 - $0) })
        #expect(steps.map { SwipeMotion.tint(-$0, in: phone) } == levels)
    }

    @Test("휴지통과 체크는 정해질 만큼 밀면 화면 안에 다 보이고, 나가는 사진을 벗어나 다음 사진 위에 놓이지 않는다", arguments: [0.46, 0.75, 2.2])
    func sign(aspect: Double) {
        let photo = Shot(id: "a", date: nil, aspect: aspect).rect(in: phone)
        let halfWidth: CGFloat = 20
        let limit = SwipeMotion.threshold(in: phone)
        #expect(SwipeMotion.sign(-limit, photo: photo, in: phone) >= halfWidth)
        #expect(SwipeMotion.sign(limit, photo: photo, in: phone) <= phone.width - halfWidth)
        for x in stride(from: 1, through: photo.maxX, by: 1) {
            #expect(SwipeMotion.sign(-x, photo: photo, in: phone) + halfWidth <= photo.maxX - x)
            #expect(SwipeMotion.sign(x, photo: photo, in: phone) - halfWidth >= photo.minX + x)
        }
    }

    @Test("짧게 튕기면 받고, 짧게 끌거나 되돌아오면 취소한다")
    func flicks() {
        let result = { (moved: CGFloat, thrown: CGFloat) in
            SwipeMotion.result(CGSize(width: moved, height: 0), predicted: CGSize(width: thrown, height: 0), in: self.phone)
        }
        #expect(result(-30, -260) == .trashed)
        #expect(result(-30, -60) == nil)
        #expect(result(-12, -400) == nil)
        #expect(result(-120, -20) == nil)
        #expect(result(-120, 60) == nil)
    }

    @Test("작은 화면과 큰 화면 모두 30컷이 겹치지 않고 한 화면에 들어간다",
          arguments: [CGSize(width: 375, height: 487), CGSize(width: 402, height: 640), CGSize(width: 440, height: 700)])
    func sheetFits(size: CGSize) {
        for count in 1...30 {
            for aspect in [0.46, 0.75, 1, 1.5] as [CGFloat] {
                let layout = SheetLayout(count: count, aspect: aspect, in: size)
                // 격자가 실제로 쓰는 칸 크기와 열 수로 줄을 채웠을 때의 넓이
                let rows = (count + layout.columns - 1) / layout.columns
                #expect(CGFloat(layout.columns) * (layout.cell.width + 4) - 4 <= size.width + 0.5)
                #expect(CGFloat(rows) * (layout.cell.height + 4) - 4 <= size.height + 0.5)
                #expect(min(layout.cell.width, layout.cell.height) >= 44 || aspect == 0.46)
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
