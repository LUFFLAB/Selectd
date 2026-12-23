import Foundation
import Testing
import UIKit
@testable import PhotoCleaner

@Suite("추천 묶음 선택과 사진 확대")
@MainActor
struct MomentSelectionTests {
    @Test("체크가 이어지는 도중 두 번째 사진에서 쓸면 앞선 사진도 유지하고 되짚을 수 있다")
    func continueChecks() {
        let ids = ["a", "b", "c", "d", "e", "f"]
        var choice = PhotoRange(start: 1, initial: [], preview: ["a", "b"],
                                in: ids, columns: 3, leading: 0, right: true)
        #expect(choice.drag(through: 1, in: ids) == ["a", "b"])
        #expect(choice.drag(through: 2, in: ids) == ["a", "b", "c"])
        #expect(choice.drag(through: 4, in: ids) == ["a", "b", "c", "d", "e"])
        #expect(choice.drag(through: 0, in: ids) == ["a"])
        #expect(choice.initial.isEmpty)
    }

    @Test("손가락이 표시를 따라잡을 때까지 양방향 모두 체크를 유지한다", arguments: [true, false])
    func catchUp(right: Bool) {
        let ids = ["a", "b", "c", "d", "e"]
        var choice = PhotoRange(start: right ? 2 : 4, initial: [], preview: ["c", "d", "e"],
                                in: ids, columns: 3, leading: 1, right: right)
        for i in [right ? 2 : 4, 3, right ? 4 : 2] {
            #expect(choice.drag(through: i, in: ids) == ["c", "d", "e"])
        }
        #expect(choice.drag(through: 3, in: ids) == (right ? ["c", "d"] : ["d", "e"]))
    }

    @Test("다른 줄이나 떨어진 사진을 쓸 때와 선택을 해제할 때는 시연 사진을 포함하지 않는다")
    func isolatedChecks() {
        let ids = ["a", "b", "c", "d", "e", "f"]
        for start in [2, 3, 4] {
            var choice = PhotoRange(start: start, initial: [], preview: ["a"],
                                    in: ids, columns: 3, leading: 0, right: true)
            #expect(choice.drag(through: start, in: ids) == [ids[start]])
        }
        var choice = PhotoRange(start: 1, initial: ["b", "d"], preview: ["a", "b"],
                                in: ids, columns: 3, leading: 0, right: true)
        #expect(choice.drag(through: 2, in: ids) == ["d"])
    }

    @Test("가로 선택 시연은 스크롤한 위치에서 온전히 보이는 한 줄만 쓴다")
    func visiblePreviewRow() {
        let ids = (0..<60).map(String.init)
        let scrolled = CGRect(x: 0, y: 630, width: 402, height: 540)
        let row = PhotoRangeSelection.row(in: scrolled, ids: ids, pitch: 135, columns: 3, leading: 0)
        #expect(row == ["18", "19", "20"])
        let clipped = CGRect(x: 0, y: 22, width: 402, height: 166)
        #expect(PhotoRangeSelection.row(in: clipped, ids: ids, pitch: 135, columns: 3, leading: 0).isEmpty)
        #expect(PhotoRangeSelection.row(in: .zero, ids: ids, pitch: 135, columns: 3, leading: 0).isEmpty)
    }

    @Test("오므린 사진이 든 줄에서 빈칸을 건너뛰고 나란한 사진만 보여 준다",
          arguments: [1, 2, 3, 4, 6, 15, 60, 200])
    func centeredPreviewRow(count: Int) {
        for width in [CGFloat(390), 600, 1024] {
            let size = CGSize(width: width, height: 710)
            let grid = PhotoGridLayout(viewport: size, count: count, centerY: 328)
            let ids = grid.centered((0..<count).map(String.init))
            let viewport = CGRect(origin: CGPoint(x: 0, y: grid.initialOffset - grid.top), size: size)
            let row = PhotoRangeSelection.row(in: viewport, ids: ids, pitch: grid.pitch,
                                              columns: grid.columns, leading: grid.leading)
            if count == 1 {
                #expect(row.isEmpty)
            } else {
                #expect(row.count == min(3, count))
                #expect(row.contains("0"))
                let indices = row.compactMap { ids.firstIndex(of: $0) }
                #expect(Set(indices.map { ($0 + grid.leading) / grid.columns }).count == 1)
                #expect(zip(indices, indices.dropFirst()).allSatisfy { $1 == $0 + 1 })
            }
        }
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
        let twice = track.offset(from: once, fingerY: 660, elapsed: step)
        #expect(twice > once && once > 120)
        #expect(track.offset(from: twice, fingerY: 360, elapsed: step) == twice)
        #expect(track.offset(from: -40, fingerY: 44, elapsed: step) == -44)
        #expect(track.offset(from: 2335, fingerY: 660, elapsed: step) == 2340)
        let short = PhotoRangeScroll(size: CGSize(width: 390, height: 640), insets: .zero, contentHeight: 130)
        #expect(short.offset(from: 0, fingerY: 640, elapsed: step) == 0)
    }

    @Test("사진 위를 쓸어서 선택하고 반대로 움직이면 쓸기 전 상태를 복원한다")
    func rangeSelection() {
        let ids = ["a", "b", "c", "d", "e", "f"]
        var pick = PhotoRange(start: 1, initial: ["a", "d"], preview: [], in: ids,
                              columns: 3, leading: 0, right: true)
        #expect(pick.drag(through: 4, in: ids) == ["a", "b", "c", "d", "e"])
        #expect(pick.drag(through: 2, in: ids) == ["a", "b", "c", "d"])
        var exclude = PhotoRange(start: 4, initial: Set(ids), preview: [], in: ids,
                                 columns: 3, leading: 0, right: true)
        #expect(exclude.drag(through: 1, in: ids) == ["a", "f"])
        #expect(exclude.drag(through: 3, in: ids) == ["a", "b", "c", "f"])
        #expect(exclude.drag(through: 7, in: ids) == Set(ids))
    }

    @Test("200장을 동시에 휴지통에 넣고 선택하지 않은 사진과 기존 결정은 유지한다")
    func bulkTrashUndo() {
        let key = UUID().uuidString
        let store = UserDefaults(suiteName: key)!
        defer { store.removePersistentDomain(forName: key) }
        let decisions = DecisionManager(defaults: store)
        decisions.apply(["kept": .kept, "older": .trashed, "later": .later])
        let items = Set((0..<200).map { "item-\($0)" })
        let previous = decisions.apply(Dictionary(uniqueKeysWithValues: items.map { ($0, PhotoDecision.trashed) }))
        #expect(decisions.trashedIDs == items.union(["older"]))
        #expect(decisions.getDecision(for: "untouched") == .undecided)
        #expect(decisions.getDecision(for: "kept") == .kept)
        #expect(decisions.getDecision(for: "later") == .later)
        decisions.restore(previous, ifCurrent: decisions.revision)
        #expect(decisions.trashedIDs == ["older"])
        #expect(decisions.decisions == ["kept": .kept, "older": .trashed, "later": .later])
    }

    @Test func multipleSetsFollowTapOrder() {
        var selected = MomentSelection()
        selected.toggle("nine", photos: ["a", "b", "c"])
        selected.toggle("ten", photos: ["d", "e"])
        #expect(selected.order == ["nine", "ten"])
        #expect(selected.number(of: "ten") == 2)
        #expect(selected.photoCount == 5)
        selected.toggle("nine", photos: ["a", "b", "c"])
        #expect(selected.number(of: "ten") == 1)
        #expect(selected.photoCount == 2)
        selected.toggle("nine", photos: ["a", "b", "c"])
        #expect(selected.order == ["ten", "nine"])
        selected.toggle("empty", photos: [])
        #expect(selected.photoCount == 5)
    }

    @Test func libraryChangesNeverAddUnselectedAssets() {
        var selected = MomentSelection()
        selected.toggle("a", photos: ["a", "b"])
        selected.toggle("d", photos: ["d", "e"])
        selected.toggle("z", photos: ["z"])
        selected.reconcile(["a": ["a", "b", "new"], "d": ["e", "d"]])
        #expect(selected.order == ["d"])
        #expect(selected.photoCount == 2)
        selected.reconcile([:])
        #expect(selected.isEmpty)
    }

    @Test func tallPairsUseFreeHeightWithoutStretchingLandscapePhotos() {
        let portrait = CGSize(width: 184, height: 276)
        let fit = ComparisonPhotos.initialZoom(size: portrait, height: 552, vertical: false)
        #expect(fit == 2)
        #expect(ComparisonPhotos.initialZoom(size: portrait, height: 414, vertical: false) == 1.5)
        #expect(ComparisonPhotos.initialZoom(size: portrait, height: 850, vertical: false) == 2.4)
        #expect(ComparisonPhotos.initialZoom(size: portrait, height: 225, vertical: true) == 1)
        #expect(ComparisonPhotos.initialZoom(size: .init(width: 300, height: 200), height: 510, vertical: false) == 1)
    }
}
