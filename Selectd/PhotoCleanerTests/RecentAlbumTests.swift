@testable import PhotoCleaner
import Photos
import Testing

@MainActor
@Suite("최근 앨범에 추가")
struct RecentAlbumTests {
    private final class Asset: PHAsset, @unchecked Sendable {
        private let name: String
        override var localIdentifier: String { name }
        override var mediaType: PHAssetMediaType { .image }

        init(_ name: String) {
            self.name = name
            super.init()
        }
    }

    private let library = MockPhotoLibraryService()
    private let decisions = DecisionManager(defaults: UserDefaults(suiteName: UUID().uuidString)!)

    private func openDeck() -> HomeViewModel {
        let deck = HomeViewModel(photoService: library, decisionManager: decisions, reviewManager: ReviewRequestManager())
        deck.open(ReviewSession(photos: [Asset("a"), Asset("b"), Asset("c")], title: ""))
        return deck
    }

    private func destination(_ id: AlbumDestination.ID) -> AlbumDestination {
        AlbumDestination(id: id, title: "여행", cover: nil, count: 1, includedCount: 0)
    }

    @Test("사진 앱에서 사라진 사진만 건너뛰고 그 앞뒤의 선택은 취소한다", arguments: ["a", "b"])
    func inaccessibleHistory(removed: String) async {
        let deck = openDeck()
        let receipt = AlbumAddition(assetIDs: ["a"], existingIDsByAlbumID: ["trip": []])
        deck.didAddToAlbums(receipt)
        deck.decide(.keep, for: "b")
        let retained = removed == "a" ? "b" : "a"
        let source = Moment(ids: [retained, "c"], month: nil, start: nil, end: nil, screenshot: false)
        let pending = PendingMoment(source: source, assets: [Asset("c")], inProgress: true)
        deck.replaceUpcoming(with: [pending], library: [source])
        #expect(deck.current?.id == "c")
        #expect(deck.canUndo)
        deck.undo()
        while deck.isBusy { await Task.yield() }
        #expect(deck.current?.id == retained)
        #expect(!deck.canUndo)
        deck.undo()
        #expect(deck.current?.id == retained)
        #expect(library.undoneAdditions == (removed == "a" ? [] : [receipt]))
        #expect(decisions.getDecision(for: removed) == .kept)
    }

    @Test("새 사진이 들어오거나 다음 사진이 사라져도 앨범 추가를 되돌릴 수 있다")
    func refreshPending() async {
        let deck = openDeck()
        let receipt = AlbumAddition(assetIDs: ["a"], existingIDsByAlbumID: ["trip": []])
        deck.didAddToAlbums(receipt)
        let moment = Moment(ids: ["a", "b", "new"], month: nil, start: nil, end: nil, screenshot: false)
        let pending = PendingMoment(source: moment, assets: [Asset("b"), Asset("new")], inProgress: false)
        deck.replaceUpcoming(with: [pending], library: [moment])
        #expect(deck.remaining.map(\.id) == ["b", "new"])
        #expect(deck.recentAlbumIDs == ["trip"])
        deck.decide(.keep, for: "b")
        #expect(deck.current?.id == "new")
        let remaining = Moment(ids: ["a", "b"], month: nil, start: nil, end: nil, screenshot: false)
        deck.replaceUpcoming(with: [], library: [remaining])
        #expect(deck.isCompleted)
        #expect(deck.canUndo)
        for id in ["b", "a"] {
            deck.undo()
            while deck.isBusy { await Task.yield() }
            #expect(deck.current?.id == id)
            #expect(deck.position == 0)
        }
        #expect(library.undoneAdditions == [receipt])
        #expect(deck.photoItems.map(\.id) == ["a", "b"])
    }

    @Test("취소 미리보기는 방금 넘긴 사진과 선택을 표시하고 복구 직후 닫힌다")
    func undoPreview() async {
        let deck = openDeck()
        #expect(deck.previous == nil)
        for action in [SwipeAction.later, .trash, .keep] {
            deck.decide(action, for: "a")
            #expect(deck.previous?.id == "a")
            #expect(deck.previous?.decision == action.decision)
            var finished = false
            deck.undo {
                finished = true
                #expect(deck.current?.id == "a")
                #expect(!deck.isBusy)
                #expect(deck.previous == nil)
            }
            while deck.isBusy { await Task.yield() }
            #expect(finished)
        }
    }

    @Test("현재 사진을 추가한 앨범만 최근 두 개까지 기억하고 새 세션에서 비운다")
    func recents() {
        let deck = openDeck()
        deck.didAddToAlbums(AlbumAddition(assetIDs: ["b"], existingIDsByAlbumID: ["unrelated": []]))
        #expect(deck.recentAlbumIDs.isEmpty)
        #expect(deck.current?.id == "a")

        deck.didAddToAlbums(AlbumAddition(assetIDs: ["a", "other"], existingIDsByAlbumID: [
            "z": [], "y": [], "x": [], "unrelated": ["a"]
        ]))
        #expect(deck.recentAlbumIDs == ["x", "y"])
        deck.didAddToAlbums(AlbumAddition(assetIDs: ["b"], existingIDsByAlbumID: ["z": []]))
        #expect(deck.recentAlbumIDs == ["z", "x"])
        deck.open(ReviewSession(photos: [Asset("c")], title: ""))
        #expect(deck.recentAlbumIDs.isEmpty)
    }

    @Test("연속 탭과 스와이프가 겹쳐도 한 장만 추가하고 그 사진의 변경만 취소한다")
    func addAndUndo() async {
        let deck = openDeck()
        deck.didAddToAlbums(AlbumAddition(assetIDs: ["a"], existingIDsByAlbumID: ["x": [], "y": []]))
        let receipt = AlbumAddition(assetIDs: ["b"], existingIDsByAlbumID: ["y": []])
        library.addResult = .success(receipt)
        let album = destination(.existing("y"))
        deck.addToAlbum(album, for: "b")
        deck.addToAlbum(album, for: "b")
        deck.decide(.trash, for: "b")
        while deck.isBusy { await Task.yield() }

        #expect(library.addCalls.count == 1)
        #expect(library.addCalls.first?.assetIDs == ["b"])
        #expect(library.addCalls.first?.albumIDs == [.existing("y")])
        #expect(deck.current?.id == "c")
        #expect(decisions.getDecision(for: "b") == .kept)
        #expect(deck.recentAlbumIDs == ["y", "x"])

        deck.undo()
        while deck.isBusy { await Task.yield() }
        #expect(library.undoneAdditions == [receipt])
        #expect(deck.current?.id == "b")
        #expect(decisions.getDecision(for: "b") == .undecided)
        #expect(decisions.getDecision(for: "a") == .kept)
    }

    @Test("이전 사진이나 최근에 쓰지 않은 앨범, 새 앨범 요청은 무시한다")
    func invalidRequests() {
        let deck = openDeck()
        deck.didAddToAlbums(AlbumAddition(assetIDs: ["a"], existingIDsByAlbumID: ["x": []]))
        deck.addToAlbum(destination(.existing("x")), for: "a")
        deck.addToAlbum(destination(.existing("y")), for: "b")
        deck.addToAlbum(destination(.draft(UUID())), for: "b")
        #expect(!deck.isBusy)
        #expect(library.addCalls.isEmpty)
        #expect(deck.current?.id == "b")
    }

    @Test("앨범 추가에 실패하면 오류를 표시하고 현재 사진을 미정으로 둔다")
    func failedAdd() async {
        let deck = openDeck()
        deck.didAddToAlbums(AlbumAddition(assetIDs: ["a"], existingIDsByAlbumID: ["x": [], "y": []]))
        library.addResult = .failure(CocoaError(.fileWriteNoPermission))
        deck.addToAlbum(destination(.existing("y")), for: "b")
        while deck.isBusy { await Task.yield() }

        #expect(deck.errorMessage != nil)
        #expect(deck.current?.id == "b")
        #expect(decisions.getDecision(for: "b") == .undecided)
        #expect(deck.recentAlbumIDs == ["x", "y"])
    }
}
