import Foundation
import Testing
@testable import PhotoCleaner

@Suite("사진 넘기며 정리하기")
@MainActor
struct FeedTests {
    private let box = Sandbox()

    private func feed(_ index: RollIndex, today: Date = noon) -> FeedModel {
        let model = FeedModel(decisions: box.open(), defaults: box.defaults, today: { today })
        model.update(index)
        return model
    }

    /// 1분 간격으로 찍은 낱장
    private func singles(_ count: Int, prefix: String = "s", from start: TimeInterval = 0) -> [Shot] {
        (0..<count).map { shot("\(prefix)\($0)", start + Double($0) * 60) }
    }

    private func burst(_ count: Int, prefix: String = "b", from start: TimeInterval = 0) -> [Shot] {
        (0..<count).map { shot("\(prefix)\($0)", start + Double($0) * 2) }
    }

    @Test("탭한 200장은 재실행해도 다시 나오지 않고 다음 사진부터 이어진다")
    func resume() {
        let index = RollIndex(singles(240))
        let first = feed(index)
        for _ in 0..<200 { first.pass() }
        #expect(first.remaining == 40)
        let second = feed(index)
        #expect(second.page?.shots.map(\.id) == ["s200"])
        #expect(second.decisions.decisions.count == 200)
    }

    @Test("이전 사진을 보는 것만으로는 결정이 바뀌지 않는다")
    func previousKeepsDecision() {
        let model = feed(RollIndex(singles(5)))
        model.pass()
        model.pass()
        let before = model.decisions.decisions
        model.previous()
        model.previous()
        #expect(model.page?.id == "s0")
        #expect(model.decisions.decisions == before)
        model.pass()
        #expect(model.page?.id == "s1")
        #expect(model.decisions.state.history.count == 2)
    }

    @Test("돌아가서 버린 사진은 실행 취소하면 남긴 상태와 그 자리로 돌아온다")
    func undoTrash() {
        let model = feed(RollIndex(singles(5)))
        model.pass()
        model.previous()
        model.trash(["s0"])
        #expect(model.page?.id == "s1")
        #expect(model.pages.count == 4)
        model.undo()
        #expect(model.page?.id == "s0")
        #expect(model.decisions.decision(for: "s0") == .kept)
    }

    @Test("필름과 격자에서 건너뛴 사진은 정하지 않고 그날이 끝나기 전에 다시 보여 준다")
    func jumps() {
        let model = feed(RollIndex(singles(4)))
        model.jump(to: "s2")
        #expect(model.decisions.decisions.isEmpty)
        model.pass()
        model.pass()
        #expect(model.page?.id == "s0")
        #expect(model.remaining == 2)
    }

    @Test("동그라미 치지 않은 컷은 넘겨도 휴지통에 가지 않는다")
    func passingNeverTrashes() {
        let model = feed(RollIndex(burst(30) + singles(1, from: 600)))
        model.toggleCircle("b3")
        model.toggleCircle("b9")
        #expect(model.dropping.isEmpty)
        model.pass()
        #expect(model.decisions.trashedIDs.isEmpty)
        #expect(model.page?.id == "s0")
        #expect(model.remaining == 1)
    }

    @Test("동그라미만 치고 휴지통을 누르면 나머지에 표시만 하고, 표시한 컷만 버리고 한 번에 되돌린다")
    func dropOthers() {
        let model = feed(RollIndex(burst(30)))
        for id in ["b3", "b9", "b20"] { model.toggleCircle(id) }
        model.dropMarked()
        #expect(model.decisions.trashedIDs.isEmpty)
        #expect(model.cuts == Set((0..<30).map { "b\($0)" }).subtracting(["b3", "b9", "b20"]))
        let shown = Set(model.dropping)
        model.dropMarked()
        #expect(model.decisions.trashedIDs == shown)
        #expect(shown.count == 27)
        #expect(model.isFinished)
        model.undo()
        #expect(model.decisions.trashedIDs.isEmpty)
        #expect(model.page?.shots.count == 30)
        #expect(model.page.map { model.isCircled("b9", in: $0) } == true)
    }

    @Test("쓸어 놓은 컷에서 동그라미는 빠지고 나머지는 아직 정하지 않은 채 남는다")
    func sweepProtectsCircles() {
        let model = feed(RollIndex(burst(10)))
        model.toggleCircle("b4")
        model.mark(Set((0..<8).map { "b\($0)" }))
        #expect(!model.cuts.contains("b4"))
        #expect(model.dropping.count == 7)
        #expect(model.decisions.trashedIDs.isEmpty)
        model.dropMarked()
        #expect(model.page?.shots.map(\.id) == ["b4", "b8", "b9"])
        #expect(model.decisions.decision(for: "b8") == nil)
    }

    @Test("아무것도 고르지 않은 장면에서 휴지통을 누르면 먼저 표시만 한다")
    func firstTapOnlyMarks() {
        let model = feed(RollIndex(burst(6)))
        #expect(model.dropping.isEmpty)
        model.dropMarked()
        #expect(model.decisions.decisions.isEmpty)
        #expect(model.dropping.count == 6)
        model.toggleCircle("b0")
        #expect(model.dropping.count == 5)
    }

    @Test("넘긴 장면을 다시 열면 동그라미 없이 보이고 새로 고를 수 있다")
    func revisitedSheet() throws {
        let model = feed(RollIndex(burst(5) + singles(1, from: 600)))
        model.pass()
        model.previous()
        let page = try #require(model.page)
        #expect(page.shots.allSatisfy { !model.isCircled($0.id, in: page) })
        model.toggleCircle("b1")
        #expect(model.isCircled("b1", in: page))
        model.mark(Set(page.shots.map(\.id)))
        #expect(model.dropping.count == 4)
        model.mark([])
        model.toggleCircle("b1")
        #expect(!model.isCircled("b1", in: page))
        #expect(model.decisions.decision(for: "b1") == .kept)
    }

    @Test("모두 동그라미 친 장면에서는 버릴 것이 없고, 넘겼다가 돌아오면 다시 고를 수 있다")
    func allCircled() {
        let model = feed(RollIndex(burst(2) + singles(1, from: 600)))
        model.toggleCircle("b0")
        #expect(model.canDrop)
        model.toggleCircle("b1")
        #expect(!model.canDrop)
        model.pass()
        model.previous()
        #expect(model.canDrop)
        model.dropMarked()
        #expect(model.cuts == ["b0", "b1"])
        #expect(model.decisions.trashedIDs.isEmpty)
    }

    @Test("동그라미를 치다 앱을 껐다 켜도 같은 장면과 동그라미가 보인다")
    func resumeSheet() throws {
        let index = RollIndex(singles(2) + burst(8, from: 600))
        let first = feed(index)
        first.pass()
        first.pass()
        first.toggleCircle("b2")
        let second = feed(index)
        let page = try #require(second.page)
        #expect(page.shots.count == 8)
        #expect(page.shots.filter { second.isCircled($0.id, in: page) }.map(\.id) == ["b2"])
    }

    @Test("격자에서 고른 사진만 버리고 보던 사진이 사라지면 남은 사진으로 옮긴다")
    func gridDecision() {
        let model = feed(RollIndex(singles(200)))
        model.decide((0..<150).map { "s\($0)" }, .trashed)
        #expect(model.decisions.trashedIDs.count == 150)
        #expect(model.page?.id == "s150")
        model.undo()
        #expect(model.page?.id == "s0")
        #expect(model.remaining == 200)
    }

    @Test("하루를 끝내면 남긴 사진을 보여 주고 다음 날짜로 이어진다")
    func recap() {
        let model = feed(RollIndex(singles(8) + singles(3, prefix: "old", from: -5 * day)))
        for _ in 0..<8 { model.pass() }
        #expect(model.position == .end)
        #expect(model.kept.count == 8)
        model.next()
        #expect(model.page?.id == "old0")
        for _ in 0..<3 { model.pass() }
        #expect(model.isFinished)
        model.undo()
        #expect(!model.isFinished)
        #expect(model.page?.id == "old2")
    }

    @Test("다른 해의 오늘은 남은 사진이 있을 때만 알린다")
    func anniversary() {
        let past = [Shot(id: "past", date: Calendar.current.date(byAdding: .year, value: -2, to: noon))]
        box.defaults.set("2026-12-20", forKey: "feed_roll")
        let model = feed(RollIndex(singles(3) + past))
        #expect(model.page?.id == "s0")
        #expect(model.anniversary?.years == 2)
        model.open(model.anniversary!.id)
        #expect(model.yearsAgo == 2)
        model.pass()
        #expect(model.page?.id == "s0")
        #expect(model.anniversary == nil)
    }

    @Test("새 사진이 들어와 장면이 다시 묶여도 보던 사진을 떠나지 않는다")
    func regroup() {
        let shots = singles(6)
        let model = feed(RollIndex(shots))
        model.pass()
        model.pass()
        model.update(RollIndex(shots + [shot("new", 118)]))
        #expect(model.page?.shots.map(\.id) == ["new", "s2"])
    }

    @Test("접근할 수 없게 된 사진의 결정은 지우지 않는다")
    func limitedAccess() {
        let shots = singles(6)
        let model = feed(RollIndex(shots))
        model.pass()
        model.trash(["s1"])
        model.update(RollIndex(Array(shots.suffix(3))))
        #expect(model.page?.id == "s3")
        #expect(model.decisions.decisions == ["s0": .kept, "s1": .trashed])
        model.update(RollIndex([]))
        #expect(model.isFinished)
        model.update(RollIndex(shots))
        #expect(model.remaining == 4)
        #expect(!model.isFinished)
    }

    @Test("표시한 컷이 낱장으로 남아도 오른쪽으로 밀면 남긴다")
    func shrunkSheet() {
        let model = feed(RollIndex([shot("a", 0), shot("b", 2)] + singles(1, from: 600)))
        model.mark(["a"])
        model.update(RollIndex([shot("a", 0)] + singles(1, from: 600)))
        #expect(model.page?.single?.id == "a")
        model.pass()
        #expect(model.decisions.decision(for: "a") == .kept)
    }

    @Test("보던 날이 사라지면 다른 날을 보여 준다")
    func lostDay() {
        box.defaults.set("2026-12-20", forKey: "feed_roll")
        let old = singles(2, prefix: "old", from: -5 * day)
        let model = feed(RollIndex(singles(1) + old))
        model.decisions.set(.kept, for: ["old0", "old1"])
        model.update(RollIndex(old))
        #expect(model.roll != nil)
        #expect(model.isFinished)
    }

    @Test("휴지통에서 되살린 일을 취소해도 볼 수 없는 장면으로 가지 않는다")
    func undoRestore() {
        let model = feed(RollIndex(singles(4)))
        model.trash(["s0"])
        model.decisions.set(nil, for: ["s0"])
        model.undo()
        #expect(model.decisions.trashedIDs == ["s0"])
        #expect(model.page?.id == "s1")
    }

    @Test("저장하지 못한 결정으로는 넘어가지 않고, 다시 켜도 앞선 결정이 그대로다")
    func failedWrite() throws {
        let model = feed(RollIndex(singles(4)))
        model.pass()
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o444], ofItemAtPath: box.url.path)
        model.pass()
        #expect(model.decisions.failure != nil)
        #expect(model.page?.id == "s1")
        #expect(model.decisions.decisions == ["s0": .kept])
        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: box.url.path)
        #expect(box.open().decisions == ["s0": .kept])
        model.pass()
        #expect(model.page?.id == "s2")
        #expect(box.open().decisions == ["s0": .kept, "s1": .kept])
    }

    @Test("동영상 2만 개를 모아 봐도 넘기는 데 걸리는 시간이 한 화면을 넘지 않는다")
    func largeRoll() {
        let model = feed(RollIndex((0..<20_000).map { shot("v\($0)", -Double($0) * 60, .video) }))
        model.open(Roll.videosID)
        model.jump(to: "v10000")
        let spent = ContinuousClock().measure {
            for _ in 0..<20 {
                model.pass()
                _ = (model.upcoming, model.preceding, model.hasPrevious, model.nearby(9).pages.count)
            }
        }
        #expect(spent / 20 < .milliseconds(16))
        #expect(model.decisions.decisions.count == 20)
    }

    @Test("다시 켠 뒤 마지막 컷에 동그라미를 쳐도 먼저 친 동그라미가 남는다")
    func circlesSurviveRelaunch() throws {
        let index = RollIndex(burst(3))
        feed(index).toggleCircle("b0")
        let model = feed(index)
        model.toggleCircle("b1")
        model.toggleCircle("b2")
        let page = try #require(model.page)
        #expect(page.shots.allSatisfy { model.isCircled($0.id, in: page) })
        model.dropMarked()
        #expect(model.cuts.isEmpty)
    }

    @Test("하루 끝에서 필름을 한 칸 옮기면 바로 옆 장면으로 간다")
    func skimFromEnd() {
        let model = feed(RollIndex(singles(8)))
        for _ in 0..<8 { model.pass() }
        #expect(model.position == .end)
        #expect(model.nearby(3).pages.last?.id == "s7")
        #expect(model.skim(by: -1) == -1)
        #expect(model.page?.id == "s6")
        #expect(model.skim(by: 5) == 1)
        #expect(model.page?.id == "s7")
    }

    @Test("다 끝낸 뒤 마지막 사진을 버리면 빈 장면에 머물지 않고 다시 끝났다고 알린다")
    func trashAfterFinish() {
        let model = feed(RollIndex(singles(1)))
        model.pass()
        let before = model.finishes
        model.trash(["s0"])
        #expect(model.position == .end)
        #expect(model.finishes == before + 1)
    }

    @Test("화면에 나오지 않은 컷과 이 장면에 없는 컷에는 X를 그리지 않는다")
    func unseenCuts() {
        let model = feed(RollIndex(burst(4) + singles(1, from: 600)))
        model.isShown = { $0 != "b2" }
        model.mark(["b0", "b1", "b2", "s0"])
        #expect(model.cuts == ["b0", "b1"])
    }

    @Test("휴지통으로 X만 그려 본 컷은 그냥 넘겨도 버려지지 않고 그날이 끝나기 전에 다시 나온다")
    func previewedCrossIsNotADecision() {
        let model = feed(RollIndex(burst(3) + singles(2, from: 600)))
        model.toggleCircle("b0")
        model.dropMarked()
        #expect(model.dropping == ["b1", "b2"])
        model.pass()
        #expect(model.decisions.decisions == ["b0": .kept])
        model.pass()
        model.pass()
        #expect(model.page?.id == "b0")
        // 직접 쓸어 표시한 컷은 넘길 때 버린다.
        model.mark(["b1"])
        model.pass()
        #expect(model.decisions.decision(for: "b1") == .trashed)
        #expect(model.decisions.decision(for: "b2") == .kept)
    }

    @Test("밀기 전에 보이는 다음 사진이 실제로 넘어가는 사진과 같다")
    func previewMatches() {
        let model = feed(RollIndex(singles(7) + burst(4, from: 900) + singles(2, prefix: "old", from: -5 * day)
            + singles(6, prefix: "far", from: -9 * day)))
        var seen = 0
        while !model.isFinished, seen < 40 {
            let ahead = model.upcoming, recap = model.recapFollows
            let here = model.page
            model.pass()
            if model.isFinished {
                #expect(ahead == nil)
                #expect(!recap)
            } else {
                #expect(recap == (model.position == .end))
                if !recap { #expect(ahead == model.page) }
                if let here, model.position != .end { #expect(model.preceding == here || here.shots.isEmpty) }
            }
            seen += 1
        }
        #expect(model.isFinished)
        #expect(model.decisions.decisions.count == 19)
    }

    @Test("동그라미를 치면 휴지통에 X가 붙을 장수를 미리 알려 준다")
    func previewCrosses() {
        let model = feed(RollIndex(burst(18)))
        #expect(model.crossable == 0)
        model.toggleCircle("b2")
        model.toggleCircle("b5")
        #expect(model.crossable == 16)
        model.dropMarked()
        #expect(model.crossable == 0)
        #expect(model.dropping.count == 16)
    }

    @Test("스크린샷과 동영상만 모아 봐도 날짜별 화면과 같은 결정을 쓴다")
    func sharedDecisions() {
        let shots = singles(2) + [shot("clip", 300, .video)] + (0..<3).map { shot("screen\($0)", 400 + Double($0), .screenshot) }
        let model = feed(RollIndex(shots))
        model.open(Roll.videosID)
        model.trash(["clip"])
        #expect(model.roll?.isDay == true)
        #expect(!model.pages.flatMap(\.shots).map(\.id).contains("clip"))
        model.open(Roll.screenshotsID)
        model.pass()
        #expect(model.index.rolls["2026-12-20"].map(model.remaining(in:)) == 2)
    }
}
