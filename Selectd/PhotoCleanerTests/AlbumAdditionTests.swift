@testable import PhotoCleaner
import Testing

@Suite("앨범에 추가")
struct AlbumAdditionTests {
    @Test("실행 취소 대상은 앨범마다 새로 추가한 사진만 포함한다")
    func undoPreservesExistingMemberships() {
        let addition = AlbumAddition(
            assetIDs: ["a", "b", "c"],
            existingIDsByAlbumID: [
                "first": ["a", "unrelated"],
                "second": ["c"],
                "complete": ["a", "b", "c"],
                "new": []
            ]
        )

        #expect(addition.albumCount == 3)
        #expect(addition.assetIDsByAlbumID == [
            "first": ["b", "c"],
            "second": ["a", "b"],
            "new": ["a", "b", "c"]
        ])
    }

    @Test("중복된 사진은 한 번만 추가하고 선택 순서를 유지한다")
    func duplicateSelectionsKeepFirstOccurrence() {
        let addition = AlbumAddition(assetIDs: ["b", "a", "b"], existingIDsByAlbumID: ["album": []])
        #expect(addition.assetIDsByAlbumID["album"] == ["b", "a"])
    }

    @Test("새로 추가하는 사진이 없으면 변경된 앨범도 없다")
    func noChanges() {
        let existing = AlbumAddition(assetIDs: ["a"], existingIDsByAlbumID: ["album": ["a"]])
        let empty = AlbumAddition(assetIDs: [], existingIDsByAlbumID: ["album": []])
        #expect(existing.albumCount == 0)
        #expect(empty.albumCount == 0)
    }
}
