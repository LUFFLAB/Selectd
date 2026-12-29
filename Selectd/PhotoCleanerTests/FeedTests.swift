import Foundation
import Testing
@testable import PhotoCleaner

@Suite("사진 넘기며 정리하기")
@MainActor
struct FeedTests {
    private let box = Sandbox()
    private let seen = SeenPhotos()

    private func feed(_ index: RollIndex, today: Date = noon) -> FeedModel {
        for id in index.days.flatMap({ index.rolls[$0]!.shots.map(\.id) }) { seen.show(id, hasPicture: true) }
        let model = FeedModel(decisions: box.open(), seen: seen, defaults: box.defaults, today: { today })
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
        #expect(second.current?.id == "s200")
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
        #expect(model.current?.id == "s0")
        #expect(model.decisions.decisions == before)
        model.pass()
        #expect(model.current?.id == "s1")
        #expect(model.decisions.state.history.count == 2)
    }

    @Test("돌아가서 버린 사진은 실행 취소하면 남긴 상태와 그 자리로 돌아온다")
    func undoTrash() {
        let model = feed(RollIndex(singles(5)))
        model.pass()
        model.previous()
        model.trash()
        #expect(model.current?.id == "s1")
        #expect(model.shots(in: model.roll!).count == 4)
        model.undo()
        #expect(model.current?.id == "s0")
        #expect(model.decisions.decision(for: "s0") == .kept)
    }

    @Test("격자에서 건너뛴 사진은 정하지 않고 그날이 끝나기 전에 다시 보여 준다")
    func jumps() {
        let model = feed(RollIndex(singles(4)))
        model.open(model.rollID!, shot: "s2")
        #expect(model.decisions.decisions.isEmpty)
        model.pass()
        model.pass()
        #expect(model.current?.id == "s0")
        #expect(model.remaining == 2)
    }

    @Test("이어 찍은 사진도 다른 사진과 똑같이 한 장씩 넘어간다")
    func burstsOneByOne() {
        let model = feed(RollIndex(singles(1) + burst(9, from: 600) + singles(1, prefix: "t", from: 1200)))
        var seen: [String] = []
        while !model.isFinished {
            seen.append(model.current!.id)
            #expect(model.burst == nil || model.burst!.shots.allSatisfy { !seen.dropLast().contains($0.id) })
            model.pass()
        }
        #expect(seen == ["s0"] + (0..<9).map { "b\($0)" } + ["t0"])
    }

    @Test("이미 남긴 컷은 펼친 사진에 섞이지 않아 전체 선택으로 버려지지 않는다")
    func burstWithoutKept() {
        let model = feed(RollIndex(burst(5) + singles(1, from: 600)))
        #expect(model.burst?.shots.count == 5)
        model.pass()
        #expect(model.burst?.shots.map(\.id) == ["b1", "b2", "b3", "b4"])
        model.trash(picked: model.burst!.shots.map(\.id))
        #expect(model.decisions.decision(for: "b0") == .kept)
        #expect(model.current?.id == "s0")
    }

    @Test("스크린샷과 영상은 이어 찍은 사진으로 묶어 부르지 않는다")
    func burstKinds() {
        let shots = (0..<4).map { shot("screen\($0)", Double($0), .screenshot) } + [shot("clip", 5, .video)]
        let model = feed(RollIndex(shots))
        while !model.isFinished {
            #expect(model.burst == nil)
            model.pass()
        }
    }

    @Test("펼쳐서 고른 컷만 버리고 정하지 않은 컷부터 한 장씩 이어진다")
    func burstSelection() {
        let model = feed(RollIndex(burst(30) + singles(1, from: 600)))
        let picked = (0..<27).map { "b\($0)" }
        model.trash(picked: picked)
        #expect(model.decisions.trashedIDs == Set(picked))
        #expect(model.current?.id == "b27")
        #expect(model.burst?.shots.count == 3)
        #expect(model.remaining == 4)
        model.undo()
        #expect(model.decisions.trashedIDs.isEmpty)
        #expect(model.burst?.shots.count == 30)
        for _ in 0..<30 { model.pass() }
        #expect(model.current?.id == "s0")
    }

    @Test("이어 찍은 사진을 보다 앱을 껐다 켜면 보던 컷부터 보인다")
    func resumeBurst() {
        let index = RollIndex(singles(2) + burst(8, from: 600))
        let first = feed(index)
        for _ in 0..<5 { first.pass() }
        #expect(feed(index).current?.id == "b3")
    }

    @Test("격자에서 고른 사진만 버리고 보던 사진이 사라지면 남은 사진으로 옮긴다")
    func gridDecision() {
        let model = feed(RollIndex(singles(200)))
        model.trash(picked: (0..<150).map { "s\($0)" })
        #expect(model.decisions.trashedIDs.count == 150)
        #expect(model.current?.id == "s150")
        model.undo()
        #expect(model.current?.id == "s0")
        #expect(model.remaining == 200)
    }

    @Test("하루를 끝내면 멈추지 않고 다음 날짜로 이어진다")
    func nextDay() {
        let model = feed(RollIndex(singles(8) + singles(3, prefix: "old", from: -5 * day)))
        for _ in 0..<8 { model.pass() }
        #expect(model.current?.id == "old0")
        #expect(model.upNext?.shot.id == "old0")
        for _ in 0..<3 { model.pass() }
        #expect(model.isFinished)
        #expect(model.upNext == nil)
        model.undo()
        #expect(!model.isFinished)
        #expect(model.current?.id == "old2")
    }

    @Test("거의 다 정리한 큰 보관함에서도 밀 때마다 다음 사진을 다시 찾지 않는다")
    func previewIsRemembered() {
        let shots = (0..<30_000).map { shot("s\($0)", -Double($0) * 1_400) }
        let model = feed(RollIndex(shots))
        model.decisions.keep(shots.dropLast().map(\.id))
        model.open(model.index.days.last!, shot: "s29999")
        _ = (model.upcoming, model.upNext)
        let spent = ContinuousClock().measure { for _ in 0..<100 { _ = (model.upcoming, model.upNext) } }
        #expect(spent / 100 < .milliseconds(1))
    }

    @Test("다 정리한 날을 둘러봐도 달력은 남은 사진이 있는 날을 이어서 권한다")
    func upNext() {
        let model = feed(RollIndex(singles(2) + singles(3, prefix: "old", from: -5 * day)))
        model.pass()
        model.pass()
        model.open("2026-12-20")
        #expect(model.current?.id == "s0")
        #expect(model.upNext?.shot.id == "old0")
        model.pass()
        #expect(model.current?.id == "s1")
        model.pass()
        #expect(model.current?.id == "old0")
    }

    @Test("다른 해의 오늘은 남은 사진이 있을 때만 알린다")
    func anniversary() {
        let past = [Shot(id: "past", date: Calendar.current.date(byAdding: .year, value: -2, to: noon))]
        box.defaults.set("2026-12-20", forKey: "feed_roll")
        let model = feed(RollIndex(singles(3) + past))
        #expect(model.current?.id == "s0")
        #expect(model.pastToday.map(\.years) == [2])
        model.open(model.pastToday[0].roll.id)
        #expect(model.yearsAgo == 2)
        model.pass()
        #expect(model.current?.id == "s0")
        #expect(model.pastToday.isEmpty)
    }

    @Test("새 사진이 들어와도 보던 사진을 떠나지 않는다")
    func regroup() {
        let shots = singles(6)
        let model = feed(RollIndex(shots))
        model.pass()
        model.pass()
        model.update(RollIndex(shots + [shot("new", 118)]))
        #expect(model.current?.id == "s2")
        #expect(model.burst?.shots.map(\.id) == ["new", "s2"])
    }

    @Test("보던 사진이 사진 앱에서 지워지면 그 뒤 사진부터 이어 간다")
    func vanished() {
        let shots = singles(6)
        let model = feed(RollIndex(shots))
        model.open(model.rollID!, shot: "s3")
        model.update(RollIndex(shots.filter { $0.id != "s3" }))
        #expect(model.current?.id == "s4")
    }

    @Test("접근할 수 없게 된 사진의 결정은 지우지 않는다")
    func limitedAccess() {
        let shots = singles(6)
        let model = feed(RollIndex(shots))
        model.pass()
        model.trash()
        model.update(RollIndex(Array(shots.suffix(3))))
        #expect(model.current?.id == "s3")
        #expect(model.decisions.decisions == ["s0": .kept, "s1": .trashed])
        model.update(RollIndex([]))
        #expect(model.isFinished)
        model.update(RollIndex(shots))
        #expect(model.remaining == 4)
        #expect(!model.isFinished)
    }

    @Test("보던 날이 사라지면 다른 날을 보여 준다")
    func lostDay() {
        box.defaults.set("2026-12-20", forKey: "feed_roll")
        let old = singles(2, prefix: "old", from: -5 * day)
        let model = feed(RollIndex(singles(1) + old))
        model.decisions.keep(["old0", "old1"])
        model.update(RollIndex(old))
        #expect(model.roll != nil)
        #expect(model.isFinished)
    }

    @Test("예전 버전의 휴지통에서 되살린 일을 취소해도 볼 수 없는 장면으로 가지 않는다")
    func undoRestore() throws {
        let index = RollIndex(singles(4))
        feed(index).trash()
        try DecisionLog(url: box.url).append(.set([Mark(id: "s0", decision: nil)]))
        let model = feed(index)
        #expect(model.current?.id == "s1")
        model.undo()
        #expect(model.decisions.trashedIDs == ["s0"])
        #expect(model.current?.id == "s1")
    }

    @Test("저장하지 못한 결정으로는 넘어가지 않고, 다시 켜도 앞선 결정이 그대로다")
    func failedWrite() throws {
        let model = feed(RollIndex(singles(4)))
        model.pass()
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o444], ofItemAtPath: box.url.path)
        model.pass()
        #expect(model.decisions.failure != nil)
        #expect(model.current?.id == "s1")
        #expect(model.decisions.decisions == ["s0": .kept])
        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: box.url.path)
        #expect(box.open().decisions == ["s0": .kept])
        model.pass()
        #expect(model.current?.id == "s2")
        #expect(box.open().decisions == ["s0": .kept, "s1": .kept])
    }

    @Test("넘어갈 사진을 그사이 위젯에서 버렸으면 그다음 사진으로 간다")
    func widgetTakesNext() {
        let model = feed(RollIndex(singles(4)))
        #expect(model.upcoming?.id == "s1")
        box.open().trash(reviewed(["s1"]))
        model.pass()
        #expect(model.current?.id == "s2")
        box.open().keep(["s3"])
        model.pass()
        #expect(model.isFinished)
    }

    @Test("위젯에서 이미 되돌려 되돌릴 것이 없어도 볼 사진이 남아 있다")
    func undoneByWidget() {
        let model = feed(RollIndex(singles(4)))
        model.trash()
        let widget = box.open()
        widget.undo()
        widget.trash(reviewed(["s1"]))
        #expect(model.undo() == nil)
        #expect(model.current?.id == "s2")
    }

    @Test("위젯이 먼저 버린 사진을 앱에서 또 버리면 다른 사진을 되돌리는 막대를 띄우지 않는다")
    func widgetTrashedFirst() {
        let model = feed(RollIndex(singles(4)))
        #expect(model.undoPoint(for: model.trash(picked: ["s0"])) == model.decisions.revision)
        box.open().trash(reviewed(["s1"]))
        box.open().trash(reviewed(["s2"]))
        #expect(model.undoPoint(for: model.trash(picked: ["s1"])) == nil)
    }

    @Test("큰 동영상 2만 개를 모아 봐도 넘기는 데 걸리는 시간이 한 화면을 넘지 않는다")
    func largeRoll() {
        let clips = (0..<20_000).map { shot("v\($0)", -Double($0) * 60, .video) }
        let model = feed(RollIndex(clips, sizes: Dictionary(uniqueKeysWithValues: clips.map { ($0.id, RollIndex.large) })))
        model.open(Roll.largeID, shot: model.index.rolls[Roll.largeID]!.shots[15_000].id)
        let spent = ContinuousClock().measure {
            for _ in 0..<20 {
                model.pass()
                _ = (model.upcoming, model.hasPrevious, model.nearby.count, model.remaining, model.queue(30).count)
            }
        }
        #expect(spent / 20 < .milliseconds(16))
        #expect(model.decisions.decisions.count == 20)
    }

    @Test("다 끝낸 뒤 마지막 사진을 버리면 빈 화면에 머물지 않고 다시 끝났다고 알린다")
    func trashAfterFinish() {
        let model = feed(RollIndex(singles(1)))
        model.pass()
        let before = model.finishes
        model.trash()
        #expect(model.current == nil)
        #expect(model.finishes == before + 1)
    }

    @Test("밀기 전에 보이는 다음 사진이 실제로 넘어가는 사진과 같다")
    func previewMatches() {
        let model = feed(RollIndex(singles(7) + burst(4, from: 900) + singles(2, prefix: "old", from: -5 * day)
            + singles(6, prefix: "far", from: -9 * day)))
        model.open("2026-12-20", shot: "s3")
        var seen = 0
        while !model.isFinished, seen < 40 {
            let ahead = model.upcoming
            if seen == 5 { model.previous() } else if seen % 3 == 0 { model.trash() } else { model.pass() }
            if seen != 5 { #expect(model.isFinished ? ahead == nil : ahead == model.current) }
            seen += 1
        }
        #expect(model.isFinished)
        #expect(model.decisions.decisions.count == 19)
    }

    @Test("스크린샷과 큰 동영상만 모아 봐도 날짜별 화면과 같은 결정을 쓴다")
    func sharedDecisions() {
        let shots = singles(2) + [shot("clip", 300, .video)] + (0..<3).map { shot("screen\($0)", 400 + Double($0), .screenshot) }
        let model = feed(RollIndex(shots, sizes: ["clip": RollIndex.large]))
        model.open(Roll.largeID)
        model.trash()
        #expect(!model.shots(in: model.index.rolls["2026-12-20"]!).map(\.id).contains("clip"))
        model.open(Roll.screenshotsID)
        for _ in 0..<3 { model.pass() }
        #expect(model.index.rolls["2026-12-20"].map(model.remaining(in:)) == 2)
    }

    // MARK: - 홈에서 권하는 묶음

    @Test("홈에서 고른 묶음이 끝나면 다른 날로 끌고 가지 않고 홈으로 돌아간다")
    func bundleEnds() {
        let model = feed(RollIndex(singles(4) + (0..<2).map { shot("screen\($0)", 900 + Double($0), .screenshot) }))
        model.open(Roll.screenshotsID)
        model.pass()
        #expect(model.current?.id == "screen1")
        #expect(model.upcoming == nil)
        model.pass()
        #expect(model.isFinished)
        #expect(model.finishes == 1)
        #expect(model.paused == nil)
        #expect(model.remaining(in: model.index.rolls["2026-12-20"]!) == 4)
    }

    @Test("중간에 나가면 홈에서 보던 사진부터 이어지고, 다 끝내면 권하지 않는다")
    func paused() {
        let index = RollIndex(singles(5) + (0..<3).map { shot("screen\($0)", 900 + Double($0), .screenshot) })
        let first = feed(index)
        #expect(first.paused == nil)
        first.open(Roll.screenshotsID)
        first.pass()
        let second = feed(index)
        #expect(second.paused?.roll.id == Roll.screenshotsID)
        #expect(second.paused?.shot.id == "screen1")
        // 다른 화면에서 몇 장 골라도 하던 자리는 그대로다.
        second.trash(picked: ["s0", "s1"])
        #expect(second.paused?.shot.id == "screen1")
        second.pass()
        second.pass()
        #expect(second.paused == nil)
        #expect(feed(index).paused == nil)
    }

    @Test("미리 받아 둘 사진은 실제로 넘어갈 순서와 같고 묶음 밖으로 나가지 않는다")
    func queue() {
        let shots = singles(3) + singles(3, prefix: "old", from: -5 * day) + [shot("screen", 900, .screenshot)]
        let model = feed(RollIndex(shots))
        let ahead = model.queue(5).map(\.id)
        var seen: [String] = []
        for _ in 0..<5 {
            seen.append(model.current!.id)
            model.pass()
        }
        #expect(ahead == seen)
        let other = feed(RollIndex(shots + [shot("screen2", 950, .screenshot)]))
        other.open(Roll.screenshotsID)
        #expect(other.queue(30).map(\.id) == ["screen2"])
    }

    @Test("하다 만 스크린샷은 다른 날을 끝내도 끼어들지 않고, 홈에서 새로 연 묶음은 앞 묶음으로 되돌아가지 않는다")
    func bundlesStayApart() {
        let index = RollIndex(singles(2) + singles(2, prefix: "old", from: -5 * day) + (0..<3).map { shot("screen\($0)", -9 * day + Double($0), .screenshot) })
        let first = feed(index)
        first.open(Roll.screenshotsID)
        first.pass()
        let second = feed(index)
        second.open("2026-12-20")
        #expect(!second.hasPrevious)
        second.pass()
        second.pass()
        #expect(second.current?.id == "old0")
    }

    @Test("보던 묶음의 남은 사진이 사진 앱에서 모두 지워지면 홈으로 돌아간다")
    func bundleVanishes() {
        let screens = (0..<2).map { shot("screen\($0)", 900 + Double($0), .screenshot) }
        let model = feed(RollIndex(singles(3) + screens))
        model.open(Roll.screenshotsID)
        model.pass()
        model.update(RollIndex(singles(3) + [screens[0]]))
        #expect(model.isFinished)
        #expect(model.finishes == 1)
        // 정리 탭에서는 남은 날을 이어서 권한다.
        #expect(model.upNext?.shot.id == "s0")
        model.open(model.upNext!.roll.id)
        #expect(model.current?.id == "s0")
    }

    /// 집에서 찍은 엿새와 여행 한 번. `isSplit`이면 여덟 장 뒤에 집에서 찍은 사진이 끼어 여행이 나뉜다.
    private func trip(_ count: Int = 20, isSplit: Bool, without gone: String? = nil, extra: [Shot] = []) -> RollIndex {
        let home = Spot(latitude: 37.5446, longitude: 127.0559), away = Spot(latitude: 33.4996, longitude: 126.5312)
        func shot(_ id: String, _ seconds: TimeInterval, _ spot: Spot) -> Shot { Shot(id: id, date: noon.addingTimeInterval(seconds), spot: spot) }
        let days = (0..<6).map { shot("home\($0)", Double($0 - 20) * day, home) }
        let trip = (0..<count).map { shot("t\($0)", Double($0) * 600 - 5 * day, away) }
        let between = isSplit ? [shot("between", 7.5 * 600 - 5 * day, home)] : []
        return RollIndex((days + trip + between).filter { $0.id != gone } + extra)
    }

    @Test("보던 여행이 둘로 나뉘어도 정리가 끝나지 않고 남은 사진을 이어 간다",
          arguments: [(looksBack: false, gone: nil, next: "t8"), (false, "t8", "t9"), (true, nil, "t8")])
    func tripSplits(looksBack: Bool, gone: String?, next: String) throws {
        let model = feed(trip(isSplit: false))
        model.open(try #require(model.index.trips.first).id)
        for _ in 0..<8 { model.pass() }
        if looksBack { model.previous() }
        let split = trip(isSplit: true, without: gone)
        #expect(split.trips.count == 2)
        model.update(split)
        #expect(!model.isFinished)
        #expect(model.current?.id == next)
        #expect(model.remaining == (gone == nil ? 12 : 11))
        #expect(model.paused?.shot.id == next)
        #expect(feed(split).paused?.shot.id == next)
    }

    @Test("앱을 꺼 둔 사이 여행이 둘로 나뉘어도 보던 사진부터 이어진다")
    func tripSplitsWhileClosed() throws {
        let model = feed(trip(isSplit: false))
        model.open(try #require(model.index.trips.first).id)
        for _ in 0..<8 { model.pass() }
        let next = feed(trip(isSplit: true))
        #expect(next.paused?.shot.id == "t8")
        #expect(next.current?.id == "t8")
    }

    @Test("나뉜 뒤쪽이 여행으로 묶기에 적으면 보던 사진을 찍은 날에서 이어 간다")
    func tripRemainderIsSmall() throws {
        let model = feed(trip(12, isSplit: false))
        model.open(try #require(model.index.trips.first).id)
        for _ in 0..<8 { model.pass() }
        let split = trip(12, isSplit: true)
        #expect(split.trips.count == 1)
        model.update(split)
        #expect(!model.isFinished)
        #expect(model.current?.id == "t8")
        #expect(model.roll?.isDay == true)
    }

    @Test("앞쪽 여행을 보고 있었으면 뒤쪽으로 건너뛰지 않는다")
    func tripSplitsBehind() throws {
        let model = feed(trip(isSplit: false))
        model.open(try #require(model.index.trips.first).id)
        for _ in 0..<3 { model.pass() }
        model.update(trip(isSplit: true))
        #expect(model.current?.id == "t3")
        #expect(model.remaining == 5)
    }

    @Test("이미 사진 앱에서 지워진 사진은 휴지통 숫자에 세지 않는다")
    func trashCount() {
        let model = feed(RollIndex(singles(3)))
        model.decisions.trash(reviewed(["s0", "s1", "gone0", "gone1"]))
        #expect(Set(model.decisions.trashed(in: ["s0": 0, "s1": 0, "s2": 0])) == ["s0", "s1"])
        #expect(model.decisions.trashedIDs.count == 4)
    }

    @Test("동영상만 모은 묶음은 어디서나 같은 단위로 세고, 사진이 섞이면 사진으로 센다")
    func tallyUnits() {
        let clips = [shot("v0", 0, .video), shot("v1", 60, .video)]
        let one = { (key: String.LocalizationValue) in String(format: String(localized: key), 1) }
        #expect(Tally(1, of: clips).total == one("common.videoCount"))
        #expect(Tally(1, of: clips).left == one("feed.leftVideos"))
        #expect(Tally(1, of: clips).selected == one("grid.selectedVideos"))
        #expect(Tally(1, of: clips + singles(1)).left == one("feed.left"))
        #expect(one("common.videoCount") != "" && Tally(clips).total != Tally(clips + singles(1)).total)
    }

    @Test("날짜 밑에는 사진과 동영상을 따로 세고, 스크린샷은 사진으로 센다")
    func shotCounts() {
        let counts = ShotCounts(singles(3) + [shot("screen", 200, .screenshot), shot("v0", 300, .video), shot("v1", 360, .video)])
        #expect(counts.photos == 4)
        #expect(counts.videos == 2)
    }

    @Test("묶음의 표지는 앞의 비슷한 몇 장이 아니라 처음부터 끝까지 고르게 고른다")
    func covers() {
        #expect(HomePicks.spread(singles(9), 3).map(\.id) == ["s0", "s4", "s8"])
        #expect(HomePicks.spread(singles(2), 3).map(\.id) == ["s0", "s1"])
        #expect(HomePicks.spread(singles(5), 1).map(\.id) == ["s0"])
    }

    private func home(_ model: FeedModel, sizes: [String: Int64] = [:], matches: [LookAlikes] = []) -> HomePicks {
        HomePicks(model: model, names: PlaceNames(defaults: box.defaults), sizes: sizes, matches: matches)
    }

    @Test("작은 동영상도 모아 보되 아직 모르는 용량을 합계에 넣지 않는다")
    func videoPicks() {
        let clips = [shot("clip", 0, .video), shot("short", 60, .video)]
        let sizes: [String: Int64] = ["clip": 1_000_000]
        let model = feed(RollIndex(clips, sizes: sizes))
        let groups = home(model, sizes: sizes).groups
        #expect(groups.map(\.id) == [.grid(Roll.videosID)])
        #expect(groups.first?.shots.map(\.id) == ["clip", "short"])
        #expect(groups.first?.bytes == nil)
    }

    @Test("큰 영상부터 용량순으로 모으고, 정리한 영상은 합계에서 빠진다")
    func largeVideos() {
        let sizes: [String: Int64] = ["a": RollIndex.large, "b": 130_000_000, "c": 8_000_000]
        let clips = [shot("a", 0, .video), shot("b", 30, .video), shot("c", 80, .video)]
        let model = feed(RollIndex(clips, sizes: sizes))
        let groups = { home(model, sizes: sizes).groups }
        #expect(groups().map(\.id) == [.grid(Roll.largeID)])
        #expect(groups().first?.shots.map(\.id) == ["b", "a"])
        #expect(groups().first?.bytes == 180_000_000)
        model.decisions.keep(["a"])
        #expect(groups().first?.bytes == 130_000_000)
        model.decisions.keep(["b"])
        #expect(groups().map(\.id) == [.grid(Roll.videosID)])
        #expect(groups().first?.bytes == 8_000_000)
        model.decisions.keep(["c"])
        #expect(home(model, sizes: sizes).isEmpty)
    }

    @Test("이어 찍은 사진은 동영상과 스크린샷을 빼고, 비슷한 사진이 있으면 그 묶음만 권한다")
    func scenePicks() {
        let screens = [shot("screen1", 30, .screenshot), shot("screen2", 31, .screenshot)]
        let model = feed(RollIndex(burst(4) + screens + [shot("video", 35, .video)]))
        let matches = [LookAlikes(ids: ["b1", "b3"])]
        let groups = home(model).groups
        #expect(groups.map(\.id) == [.scenes(.series), .grid(Roll.videosID), .grid(Roll.screenshotsID)])
        #expect(groups.first?.shots.map(\.id) == ["b0", "b1", "b2", "b3"])
        #expect(home(model, matches: matches).groups.first?.id == .scenes(.similar))
        #expect(home(model, matches: matches).groups.first?.shots.map(\.id) == ["b1", "b3"])
        model.decisions.keep(["b0", "b1", "b2"])
        #expect(home(model, matches: matches).groups.map(\.id) == [.grid(Roll.videosID), .grid(Roll.screenshotsID)])
    }

    @Test("닮은 장면과 큰 영상이 확인돼도 홈 카드의 자리는 바뀌지 않는다")
    func spotlightIdentity() {
        let shots = burst(3) + [shot("clip", 60, .video), shot("screen", 120, .screenshot)]
        let model = feed(RollIndex(shots))
        let before = home(model)
        #expect(before.spotlights.map(\.id) == [.photos, .videos, .screenshots])
        #expect(before.groups.map(\.id) == [.scenes(.series), .grid(Roll.videosID), .grid(Roll.screenshotsID)])

        let sizes = ["clip": RollIndex.large]
        model.update(RollIndex(shots, sizes: sizes))
        let after = home(model, sizes: sizes, matches: [LookAlikes(ids: ["b0", "b2"])])
        #expect(after.spotlights.map(\.id) == before.spotlights.map(\.id))
        #expect(after.groups.map(\.id) == [.scenes(.similar), .grid(Roll.largeID), .grid(Roll.screenshotsID)])
    }

    @Test("보던 카드가 사라지면 같은 자리나 마지막 카드로 가고, 비면 자리를 잊는다")
    func spotlightPage() {
        let video = shot("clip", 60, .video)
        let screen = shot("screen", 120, .screenshot)
        let model = feed(RollIndex(burst(3) + [video, screen]))
        let all = home(model)
        model.update(RollIndex(burst(3) + [screen]))
        let two = home(model)
        #expect(two.page(keeping: .videos, from: all) == .screenshots)
        model.update(RollIndex([video]))
        let one = home(model)
        #expect(one.page(keeping: .screenshots, from: two) == .videos)
        #expect(all.page(keeping: .videos, from: one) == .videos)
        #expect(HomePicks().page(keeping: .videos, from: one) == nil)
        #expect(all.page(keeping: nil, from: HomePicks()) == .photos)
    }

    @Test("추천 다섯 자리가 차면 여행은 아래에 두고, 자리가 나면 첫 여행만 올린다")
    func spotlightLimit() throws {
        let today = burst(20) + [shot("clip", 60, .video), shot("screen", 120, .screenshot)]
        let past = singles(3, prefix: "past", from: -365 * day)
        let model = feed(trip(16, isSplit: true, extra: today + past))
        let anniversary = try #require(model.pastToday.first?.roll.id)
        let busiest = try #require(model.index.days.first)
        let trips = model.index.trips.map(\.id)
        let first = try #require(trips.first)
        let full = home(model)
        #expect(full.spotlights.map(\.id) == [.photos, .videos, .screenshots, .roll(anniversary), .roll(busiest)])
        #expect(full.shelfTrips.map(\.id) == trips)
        #expect(full.shelfDays.map(\.id) == full.days.dropFirst(2).map(\.id))

        model.decisions.keep(["clip"])
        let next = home(model)
        #expect(next.spotlights.map(\.id) == [.photos, .screenshots, .roll(anniversary), .roll(busiest), .roll(first)])
        #expect(next.shelfTrips.map(\.id) == Array(trips.dropFirst()))
    }

    @Test("지난해 오늘이 가장 많이 찍은 날이어도 한 번만 권하고, 이어서 정리할 때는 다른 날만 남긴다")
    func spotlightDays() throws {
        let ordinary = singles(3) + singles(2, prefix: "old", from: -day)
        let model = feed(RollIndex(ordinary + singles(20, prefix: "past", from: -365 * day)))
        let anniversary = try #require(model.pastToday.first?.roll.id)
        let picks = home(model)
        #expect(picks.spotlights.map(\.id) == [.roll(anniversary)])
        #expect(picks.shelfDays.map(\.id) == model.index.days.filter { $0 != anniversary })
        model.open(anniversary)
        model.pass()
        let paused = home(model)
        #expect(paused.resume?.id == anniversary)
        #expect(paused.spotlights.isEmpty)
        #expect(paused.shelfDays.map(\.id) == picks.shelfDays.map(\.id))
    }

    @Test("하던 날은 홈에 한 번만 나오고 보던 사진부터 이어진다")
    func homeShowsOnce() {
        let past = singles(4, prefix: "past", from: -2 * 365 * 86400)
        let days = singles(3) + singles(3, prefix: "old", from: -86400) + past
        let model = feed(RollIndex(days))
        let anniversary = model.pastToday[0].roll.id
        #expect(home(model).days.first?.id == anniversary)
        #expect(home(model).days.first?.highlight != nil)
        model.open(anniversary)
        model.pass()
        #expect(home(model).resume?.id == anniversary)
        #expect(home(model).resume?.covers.first?.id == model.current?.id)
        #expect(!home(model).days.contains { $0.id == anniversary })

        let other = model.index.days.first { $0 != anniversary }!
        model.open(other)
        model.pass()
        #expect(home(model).resume?.id == other)
        #expect(!home(model).days.contains { $0.id == other })
        #expect(home(model).days.filter { $0.id == anniversary }.count == 1)
    }

    @Test("하던 연도는 이어서 정리에만 나오고, 다시 켜도 같은 사진을 보여 준다")
    func resumeYear() throws {
        let index = RollIndex(singles(4, from: -365 * day), today: noon)
        let id = RollIndex.yearID(try #require(index.years.first))
        let model = feed(index)
        model.open(id)
        model.pass()
        let picks = home(feed(index))
        #expect(picks.resume?.id == id)
        #expect(picks.resume?.covers.first?.id == "s1")
        #expect(picks.years.isEmpty)
    }

    @Test("닮은 사진은 두 장 넘게 남았을 때만 권한다")
    func pendingLookAlikes() {
        let model = feed(RollIndex(singles(5)))
        let groups = [LookAlikes(ids: ["s0", "s1", "s2"]), LookAlikes(ids: ["s3", "s4"]), LookAlikes(ids: ["gone", "s0"])]
        model.decisions.keep(["s0", "s3"])
        #expect(SceneSource.similar.groups(in: model, matches: groups).map { $0.map(\.id) } == [["s1", "s2"]])
    }

    @Test("비슷한 사진에서 몇 장을 지워도 묶음의 자리가 그대로이고, 되돌리면 있던 자리로 돌아온다")
    func lookAlikesStayInPlace() {
        let model = feed(RollIndex(singles(15)))
        let groups = [0..<8, 8..<13, 13..<15].map { LookAlikes(ids: $0.map { "s\($0)" }) }
        var list = SteadyGroups()
        func update() { list.update(SceneSource.similar.groups(in: model, matches: groups)) }
        update()
        let ids = list.groups.map(\.id)
        #expect(list.groups.map(\.shots.count) == [8, 5, 2])

        model.trash(picked: ["s0", "s1", "s2", "s3"])
        update()
        #expect(list.groups.map(\.shots.count) == [4, 5, 2])
        #expect(list.groups.map(\.id) == ids)

        model.trash(picked: ["s4", "s5", "s6", "s7"])
        update()
        #expect(list.groups.map(\.shots.count) == [5, 2])
        model.decisions.undo()
        update()
        #expect(list.groups.map(\.shots.count) == [4, 5, 2])
        #expect(list.groups.map(\.id) == ids)
    }

    @Test("그림이 뜨지 않았거나 뒤에 가려진 사진은 버려지지 않고 그 자리에 머문다")
    func unseenPhotosStay() {
        let shots = singles(3)
        let seen = SeenPhotos()
        let model = FeedModel(decisions: box.open(), seen: seen, defaults: box.defaults, today: { noon })
        model.update(RollIndex(shots))
        #expect(!model.trash())
        #expect(model.current?.id == "s0")
        seen.show("s0", hasPicture: false)
        #expect(!model.trash())
        seen.show("s0", hasPicture: true)
        #expect(model.trash())
        #expect(!model.trash())
        #expect(model.decisions.trashedIDs == ["s0"])
        seen.forget("s0")
        #expect(seen.photo("s0") == nil)
    }

    @Test("전체 선택에서 빈칸으로 나온 사진만 빠지고, 화면 아래에 있는 사진은 함께 버려진다")
    func blankPhotosStaySelected() {
        let seen = SeenPhotos()
        let model = FeedModel(decisions: box.open(), seen: seen, defaults: box.defaults, today: { noon })
        model.update(RollIndex(singles(4)))
        seen.show("s0", hasPicture: true)
        seen.show("s1", hasPicture: false)
        #expect(model.trash(picked: ["s0", "s1", "s2", "s3"]) == ["s0", "s2", "s3"])
        #expect(model.decisions.decision(for: "s1") == nil)
        seen.show("s1", hasPicture: true)
        #expect(model.trash(picked: ["s1"]) == ["s1"])
    }
}
