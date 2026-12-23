@testable import PhotoCleaner
import Photos
import Testing

@MainActor
@Suite("보관함 항목 열기")
struct LibraryDestinationTests {
    private final class Asset: PHAsset, @unchecked Sendable {
        private let name: String
        private let type: PHAssetMediaType

        override var localIdentifier: String { name }
        override var mediaType: PHAssetMediaType { type }

        init(_ name: String, _ type: PHAssetMediaType = .image) {
            self.name = name
            self.type = type
            super.init()
        }
    }

    @Test("탭한 사진부터 미정인 사진만 한 바퀴 연다", arguments: [PhotoGrid.Scope.all, .album, .remaining])
    func photos(_ scope: PhotoGrid.Scope) throws {
        let visible = [Asset("a"), Asset("b"), Asset("c"), Asset("video", .video), Asset("d"), Asset("e")]
        let route = LibraryDestination(opening: Asset("c"), in: visible, scope: scope,
                                       decisions: ["b": .kept, "d": .later], title: "여름")
        guard case .photos(let session) = route else {
            Issue.record("사진 정리 화면을 열어야 합니다.")
            return
        }
        let batch = try #require(session.batch(at: 0))
        #expect(batch.title == "여름")
        #expect(batch.assets.map(\.localIdentifier) == ["c", "e", "a"])
        #expect(session.collectionCount == 3)
    }

    @Test("전체와 동영상 탭 모두 선택한 영상부터 재생한다", arguments: [PhotoGrid.Scope.all, .videos])
    func videos(_ scope: PhotoGrid.Scope) {
        let tapped = Asset("c", .video)
        var visible = [Asset("a", .video), Asset("b", .video), tapped, Asset("d", .video)]
        if scope == .all { visible.insert(Asset("image"), at: 3) }
        let route = LibraryDestination(opening: tapped, in: visible, scope: scope,
                                       decisions: ["b": .later], title: "")
        guard case .videos(let batch) = route else {
            Issue.record("동영상 정리 화면을 열어야 합니다.")
            return
        }
        #expect(batch.assets.map(\.localIdentifier) == ["c", "d", "a"])
    }

    @Test("보관했거나 건너뛴 항목은 전체에서 원본으로 연다", arguments: [PhotoDecision.kept, .later])
    func preview(_ decision: PhotoDecision) {
        let tapped = Asset("b")
        let route = LibraryDestination(opening: tapped, in: [Asset("a"), tapped], scope: .all,
                                       decisions: ["b": decision], title: "")
        guard case .preview(let photo) = route else {
            Issue.record("원본을 열어야 합니다.")
            return
        }
        #expect(photo.id == "b")
    }

    @Test("건너뛴 항목에서만 건너뛴 사진을 다시 정리한다")
    func later() {
        let tapped = Asset("b")
        let route = LibraryDestination(opening: tapped, in: [Asset("a"), tapped], scope: .later,
                                       decisions: ["a": .later, "b": .later], title: "")
        guard case .photos(let session) = route else {
            Issue.record("건너뛴 사진을 다시 정리해야 합니다.")
            return
        }
        #expect(session.batch(at: 0)?.assets.map(\.localIdentifier) == ["b", "a"])
    }
}
