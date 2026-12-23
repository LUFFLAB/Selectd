@testable import PhotoCleaner
import Photos
import Testing

@MainActor
@Suite("사진 연속 정리")
struct SwipeSessionTests {
    private nonisolated static func available(_ count: Int) -> Bool {
        let access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard access == .authorized || access == .limited else { return false }
        let options = PHFetchOptions()
        options.fetchLimit = count
        return PHAsset.fetchAssets(with: .image, options: options).count >= count
    }

    private let defaults = UserDefaults(suiteName: UUID().uuidString)!

    private func model(_ decisions: DecisionManager) -> HomeViewModel {
        HomeViewModel(photoService: MockPhotoLibraryService(), decisionManager: decisions, reviewManager: ReviewRequestManager())
    }

    private final class GridAsset: PHAsset, @unchecked Sendable {
        let number: String
        override var localIdentifier: String { number }
        override var mediaType: PHAssetMediaType { .image }

        init(_ index: Int) {
            number = String(index)
            super.init()
        }
    }

    @Test("탭한 200장은 재실행해도 다시 나오지 않는다")
    func keepsAllOnRelaunch() {
        let photos = (0..<200).map(GridAsset.init)
        let session = ReviewSession(photos: photos, title: "")
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(session)
        for index in photos.indices {
            #expect(deck.current?.id == String(index))
            #expect(deck.position == index % Moment.capacity)
            deck.tap(.keepAndAdvance)
        }
        #expect(deck.isCompleted)
        #expect(deck.reviewedCount(.kept) == 200)
        #expect(decisions.trashedIDs.isEmpty)
        #expect(decisions.decisionHistory.isEmpty)
        let restored = DecisionManager(defaults: defaults)
        let next = model(restored)
        next.open(session)
        #expect(next.isCompleted)
        #expect(photos.allSatisfy { restored.getDecision(for: $0.localIdentifier) == .kept })
    }

    @Test("건너뛴 사진을 다시 열어 탭하면 그 한 장만 남고 왼쪽 탭은 기록을 바꾸지 않는다")
    func tappedFromLater() {
        let session = ReviewSession(photos: (0..<3).map(GridAsset.init), title: "")
        let decisions = DecisionManager(defaults: defaults)
        decisions.apply(["0": .later, "1": .later, "2": .later])
        let deck = model(decisions)
        deck.open(session)
        deck.tap(.keepAndAdvance)
        deck.tap(.previous)
        #expect(deck.current?.id == "0")
        let saved = DecisionManager(defaults: defaults)
        #expect(saved.decisions == ["0": .kept, "1": .later, "2": .later])
        let reopened = model(saved)
        reopened.open(session)
        #expect(reopened.current?.id == "1")
    }

    @Test("왼쪽 탭은 취소 한도와 상관없이 본 순서대로 돌아가고 다시 넘겨도 중복 기록하지 않는다")
    func storyHistory() {
        defaults.set(2, forKey: "max_undo_count")
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<60).map(GridAsset.init), title: ""))
        for _ in 0..<48 { deck.tap(.keepAndAdvance) }
        let revision = decisions.revision
        for index in (0..<48).reversed() {
            deck.tap(.previous)
            #expect(deck.current?.id == String(index))
            #expect(deck.remaining.contains { $0.id == String(index) })
            #expect(decisions.getDecision(for: String(index)) == .kept)
        }
        deck.tap(.previous)
        #expect(deck.current?.id == "0")
        for index in 1...48 {
            deck.tap(.keepAndAdvance)
            #expect(deck.current?.id == String(index))
        }
        #expect(deck.currentCardIndex == 48)
        #expect(decisions.revision == revision)
        #expect(decisions.getDecision(for: "48") == .undecided)
        #expect(deck.stagedPhotos.map(\.id) == ["48", "49", "47"])
    }

    @Test("표지와 썸네일은 건너뛴 사진을 남기지 않는다")
    func directJumps() {
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<200).map(GridAsset.init), title: ""))
        deck.prepareStories()
        deck.show("5")
        deck.showStory(deck.stories[3])
        #expect(deck.current?.id == "36")
        #expect(decisions.decisions.isEmpty)
        deck.tap(.keepAndAdvance)
        deck.showStory(deck.stories[0])
        #expect(deck.current?.id == "0")
        #expect(decisions.decisions == ["36": .kept])
        deck.tap(.previous)
        #expect(deck.current?.id == "36")
        deck.tap(.keepAndAdvance)
        #expect(deck.current?.id == "0")
        #expect(decisions.decisions == ["36": .kept])
    }

    @Test("되돌아가 삭제한 사진은 실행 취소하면 남긴 상태로 복구된다")
    func changeTapDecision() async {
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<15).map(GridAsset.init), title: ""))
        for _ in 0..<13 { deck.tap(.keepAndAdvance) }
        deck.tap(.previous)
        deck.tap(.previous)
        #expect(deck.current?.id == "11")
        deck.decide(.trash, for: "11")
        #expect(deck.current?.id == "12")
        #expect(decisions.trashedIDs == ["11"])
        deck.tap(.keepAndAdvance)
        deck.tap(.keepAndAdvance)
        #expect(deck.current?.id == "14")
        #expect(deck.previous?.id == "11")
        deck.undo()
        while deck.isBusy { await Task.yield() }
        #expect(deck.current?.id == "11")
        #expect(decisions.getDecision(for: "11") == .kept)
        #expect(deck.reviewedCount(.kept) == 14)
        deck.tap(.keepAndAdvance)
        #expect(deck.current?.id == "14")
        #expect(!deck.canUndo)
    }

    @Test("마지막 장에서 돌아가도 보던 사진을 다시 정리할 필요가 없다")
    func lastTap() {
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<2).map(GridAsset.init), title: ""))
        deck.tap(.keepAndAdvance)
        #expect(deck.stagedPhotos.map(\.id) == ["1", "0"])
        #expect(deck.nextPhoto == nil)
        deck.tap(.keepAndAdvance)
        #expect(deck.isCompleted && deck.canGoBack)
        deck.tap(.previous)
        #expect(deck.current?.id == "1")
        deck.tap(.previous)
        #expect(deck.stagedPhotos.map(\.id) == ["0", "1"])
        deck.tap(.keepAndAdvance)
        deck.tap(.keepAndAdvance)
        #expect(deck.isCompleted)
        #expect(decisions.decisions == ["0": .kept, "1": .kept])
    }

    @Test("이전 사진을 펼치면 그 사진과 남은 사진만 보이고 선택 취소 시 원래 결정이 유지된다")
    func revisitedGrid() async {
        let photos = (0..<5).map(GridAsset.init)
        let source = Moment(ids: photos.map(\.localIdentifier), month: nil, start: nil, end: nil, screenshot: false)
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: photos, title: ""))
        deck.tap(.keepAndAdvance)
        deck.tap(.keepAndAdvance)
        deck.tap(.previous)
        let pending = await PendingLibrary.load(photos, moments: [source], filed: [], decisions: decisions.decisions, active: "")
        let day = pending.day(containing: photos[1])
        #expect(day.assets.map(\.localIdentifier) == ["1", "2", "3", "4"])
        #expect(day.assets.map(\.localIdentifier) == deck.remaining.map(\.id))
        deck.trashSelection(["1", "3"])
        #expect(deck.current?.id == "2")
        #expect(decisions.trashedIDs == ["1", "3"])
        deck.undo()
        #expect(deck.current?.id == "1")
        #expect(decisions.decisions == ["0": .kept, "1": .kept])
        deck.tap(.keepAndAdvance)
        #expect(deck.current?.id == "2")
    }

    @Test("다른 묶음이 있을 때만 표지를 펼치고 마지막 묶음에서 취소하면 다시 보인다")
    func availableStories() async {
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<12).map(GridAsset.init), title: ""))
        #expect(!deck.hasOtherStories)
        deck.open(ReviewSession(photos: (0..<13).map(GridAsset.init), title: ""))
        #expect(deck.hasOtherStories)
        deck.prepareStories()
        #expect(deck.stories.map { $0.cover.id } == ["0", "12"])
        deck.showStory(deck.stories[1])
        #expect(deck.hasOtherStories)
        #expect(decisions.decisions.isEmpty)
        deck.decide(.trash, for: "12")
        #expect(!deck.hasOtherStories)
        #expect(deck.current?.id == "0")
        deck.undo()
        while deck.isBusy { await Task.yield() }
        #expect(deck.hasOtherStories)
        #expect(deck.current?.id == "12")
        #expect(decisions.trashedIDs.isEmpty)
    }

    @Test("묶음에서 체크한 항목만 지우고 한 번에 돌린다")
    func deleteSelection() async {
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<18).map(GridAsset.init), title: ""))
        deck.show("7")
        deck.trashSelection(["7", "12"])
        #expect(decisions.decisions.isEmpty)
        deck.trashSelection(["1", "7", "11"])
        #expect(decisions.trashedIDs == ["1", "7", "11"])
        #expect(deck.current?.id == "8")
        #expect(deck.undoCount == 3)
        #expect(deck.remaining.count == 9)
        deck.decide(.keep, for: "8")
        deck.undo()
        while deck.isBusy { await Task.yield() }
        #expect(deck.current?.id == "8")
        deck.undo()
        #expect(decisions.trashedIDs.isEmpty)
        #expect(deck.current?.id == "7")
        #expect(deck.remaining.count == 12)
        #expect(!deck.canUndo)
    }

    @Test("마지막 묶음까지 건너가도 미결정 사진으로 돌아오고 같은 사진을 중복 처리하지 않는다")
    func untouchedImagesRemain() async {
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<29).map(GridAsset.init), title: ""))
        deck.prepareStories()
        deck.showStory(deck.stories.last!)
        deck.show("28")
        deck.decide(.keep, for: "28")
        #expect(deck.current?.id == "0")
        deck.trashSelection(Set(deck.remaining.map(\.id)))
        #expect(deck.current?.id == "12")
        #expect(deck.undoCount == 12)
        while let current = deck.current {
            #expect(decisions.getDecision(for: current.id) == .undecided)
            deck.decide(.keep, for: current.id)
        }
        #expect(deck.reviewedCount(.kept) == 17)
        #expect(deck.reviewedCount(.trashed) == 12)
        #expect(deck.currentCardIndex == 29)
    }

    @Test("다른 화면에서 이미 바뀐 사진은 예전 선택 창에서 지우지 않는다")
    func staleSelection() {
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<5).map(GridAsset.init), title: ""))
        decisions.recordDecision(for: "2", decision: .kept)
        deck.trashSelection(["1", "2"])
        #expect(decisions.trashedIDs.isEmpty)
        #expect(decisions.getDecision(for: "2") == .kept)
        #expect(!deck.canUndo)
    }

    @Test("한 장과 여러 장을 번갈아 처리해도 실행 취소 횟수를 지킨다")
    func boundedHistory() async {
        defaults.set(2, forKey: "max_undo_count")
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(photos: (0..<9).map(GridAsset.init), title: ""))
        deck.decide(.keep, for: "0")
        deck.trashSelection(["1", "2"])
        deck.decide(.trash, for: "3")
        deck.undo()
        while deck.isBusy { await Task.yield() }
        deck.undo()
        #expect(!deck.canUndo)
        #expect(decisions.trashedIDs.isEmpty)
        #expect(decisions.getDecision(for: "0") == .kept)
    }

    @Test("펼친 사진부터 같은 날의 다음 묶음까지 순서대로 넘기고 앞쪽 사진도 잃지 않는다")
    func continueFromGrid() {
        let photos = (0..<17).map(GridAsset.init)
        let groups = [0..<12, 15..<17, 12..<15].map { range in
            let assets = Array(photos[range])
            let moment = Moment(ids: assets.map(\.localIdentifier), month: nil, start: nil, end: nil, screenshot: false)
            return PendingMoment(source: moment, assets: assets, inProgress: false)
        }
        let pending = PendingLibrary(moments: groups, byID: Dictionary(uniqueKeysWithValues: photos.map { ($0.localIdentifier, $0) }),
                                     photos: photos, videos: [], screenshots: [], unfiled: [], laterCount: 0)
        let batch = ReviewBatch(assets: Array(photos.prefix(15)), title: "")
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(moments: groups[...]))
        let order = pending.continuing(from: "11", in: batch)
        #expect(order.flatMap(\.assets).prefix(6).map(\.localIdentifier) == ["11", "12", "13", "14", "0", "1"])
        let noDate = pending.day(containing: photos[7])
        #expect(noDate.assets.prefix(3).map(\.localIdentifier) == ["7", "8", "9"])
        deck.replaceUpcoming(with: order, library: groups.map(\.source))
        for index in 11...14 {
            #expect(deck.current?.id == String(index))
            deck.decide(.keep, for: String(index))
        }
        #expect(decisions.getDecision(for: "0") == .undecided)
        #expect(order.flatMap(\.assets).map(\.localIdentifier).sorted() == photos.map(\.localIdentifier).sorted())
        let currentFirst = ReviewBatch(assets: [photos[13]] + Array(photos.prefix(12)), title: "")
        let resumed = pending.continuing(from: "13", in: currentFirst)
        #expect(resumed.flatMap(\.assets).prefix(3).map(\.localIdentifier) == ["13", "0", "1"])
    }

    @Test("같은 날의 여러 묶음에서 아직 결정하지 않은 사진만 모은다", .enabled(if: available(6)))
    func pendingDay() async {
        let result = PHAsset.fetchAssets(with: .image, options: nil)
        let assets = (0..<6).map { result[$0] }
        let groups = assets.map { asset in
            Moment(ids: [asset.localIdentifier], month: nil, start: asset.creationDate,
                   end: asset.creationDate, screenshot: false)
        }
        let excluded: [String: PhotoDecision] = [assets[3].localIdentifier: .kept,
                                                 assets[4].localIdentifier: .trashed,
                                                 assets[5].localIdentifier: .later]
        let pending = await PendingLibrary.load(assets, moments: groups.reversed(), filed: [],
                                                decisions: excluded, active: "", resume: assets[2].localIdentifier)
        let batch = pending.day(containing: assets[0])
        #expect(batch.assets.first?.localIdentifier == assets[0].localIdentifier)
        guard let anchor = assets[0].creationDate else {
            #expect(batch.assets.map(\.localIdentifier) == [assets[0].localIdentifier])
            return
        }
        let expected = assets.prefix(3).filter { item in
            item.creationDate.map { Calendar.current.isDate($0, inSameDayAs: anchor) } ?? false
        }
        #expect(Set(batch.assets.map(\.localIdentifier)) == Set(expected.map(\.localIdentifier)))
    }

    @Test("묶음이 바뀌어도 결정은 한 장씩 기록되고 이전 묶음까지 취소된다", .enabled(if: available(3)))
    func crossesBoundary() async {
        let images = PHAsset.fetchAssets(with: .image, options: nil)
        let groups = (0..<3).map { i in
            PendingMoment(source: Moment(ids: [images[i].localIdentifier], month: nil, start: nil, end: nil, screenshot: false),
                          assets: [images[i]], inProgress: false)
        }
        let decisions = DecisionManager(defaults: defaults)
        let deck = model(decisions)
        deck.open(ReviewSession(moments: groups[1...]))
        #expect(deck.momentID == groups[1].id)
        deck.decide(.trash, for: groups[1].id)
        deck.decide(.keep, for: groups[1].id)
        #expect(decisions.getDecision(for: groups[1].id) == .trashed)
        #expect(deck.current?.id == groups[2].id)
        #expect(deck.momentID == groups[2].id)
        #expect(deck.position == 0)
        deck.decide(.later, for: groups[2].id)
        #expect(deck.isCompleted)
        #expect(decisions.getDecision(for: groups[2].id) == .later)
        for index in [2, 1] {
            deck.undo()
            while deck.isBusy { await Task.yield() }
            #expect(deck.current?.id == groups[index].id)
            #expect(deck.momentID == groups[index].id)
            #expect(decisions.getDecision(for: groups[index].id) == .undecided)
        }
        #expect(!deck.canUndo)
    }

    @Test("사진을 다시 묶어도 홈에서 보던 사진과 추천에서 진행한 묶음을 함께 유지한다", .enabled(if: available(6)))
    func resumeAfterRegrouping() {
        let images = PHAsset.fetchAssets(with: .image, options: nil)
        let photos = (0..<6).map { images[$0] }
        let ids = photos.map(\.localIdentifier)
        let groups = [Array(ids.prefix(3)), Array(ids.suffix(3))].map {
            Moment(ids: $0, month: nil, start: nil, end: nil, screenshot: false)
        }
        var available = Dictionary(uniqueKeysWithValues: zip(ids, photos))
        available[ids[0]] = nil
        let picks = PendingMoment.picks(groups, from: available, active: ids[0], resume: ids[4])
        #expect(picks.map(\.id) == [ids[3], ids[0]])
        #expect(picks.map(\.inProgress) == [false, true])
        #expect(picks.flatMap(\.assets).map(\.localIdentifier) == [ids[4], ids[5], ids[3], ids[1], ids[2]])

        available[ids[4]] = nil
        let fallback = PendingMoment.picks(groups, from: available, active: ids[0], resume: ids[4])
        #expect(fallback.flatMap(\.assets).map(\.localIdentifier) == [ids[1], ids[2], ids[3], ids[5]])
    }

    @Test("진행 중인 날의 다른 묶음보다 다른 날짜를 먼저 추천한다", .enabled(if: available(6)))
    func spreadsDatesAcrossRecommendations() {
        let images = PHAsset.fetchAssets(with: .image, options: nil)
        let photos = (0..<6).map { images[$0] }
        let ids = photos.map(\.localIdentifier)
        let sameDay = Date.now
        let otherDay = sameDay.addingTimeInterval(-172_800)
        let groups = [
            Moment(ids: [ids[0], ids[1]], month: nil, start: sameDay, end: sameDay, screenshot: false),
            Moment(ids: [ids[2], ids[3]], month: nil, start: sameDay, end: sameDay, screenshot: false),
            Moment(ids: [ids[4], ids[5]], month: nil, start: otherDay, end: otherDay, screenshot: false)
        ]
        let available = Dictionary(uniqueKeysWithValues: zip(ids, photos)).filter { $0.key != ids[3] }
        let ordered = PendingMoment.picks(groups, from: available, active: ids[2])
        #expect(ordered.map(\.id) == [ids[2], ids[4], ids[0]])
    }

    @Test("12장째를 넘기면 다음 사진이 바로 보이고 이미 결정한 사진은 건너뛴다", .enabled(if: available(14)))
    func loadsMorePhotos() {
        let images = PHAsset.fetchAssets(with: .image, options: nil)
        let photos = (0..<14).map { images[$0] }
        let decisions = DecisionManager(defaults: defaults)
        decisions.apply([photos[12].localIdentifier: .kept])
        let deck = model(decisions)
        deck.open(ReviewSession(photos: photos, title: ""))
        for photo in photos.prefix(12) {
            #expect(deck.current?.id == photo.localIdentifier)
            deck.decide(.later, for: photo.localIdentifier)
        }
        #expect(deck.current?.id == photos[13].localIdentifier)
        #expect(deck.count == 1)
        #expect(deck.position == 0)
        #expect(!deck.isCompleted)
    }
}
