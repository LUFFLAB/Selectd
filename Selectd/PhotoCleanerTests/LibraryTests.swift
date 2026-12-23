import Photos
import Testing
@testable import PhotoCleaner

@Suite("사진 보관함 읽기")
@MainActor
struct LibraryTests {
    private nonisolated static var hasAccess: Bool {
        PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized
    }

    @Test("모든 사진과 영상이 날짜별 롤에 한 번씩 들어간다", .enabled(if: hasAccess))
    func load() async {
        let service = PhotoLibraryService()
        await service.load()
        let placed = service.index.days.flatMap { service.index.rolls[$0]!.shots.map(\.id) }
        #expect(!placed.isEmpty)
        #expect(placed.count == service.assets.count)
        #expect(Set(placed) == Set(service.assets.keys))
    }

    @Test("확인한 사진 가운데 하나라도 없으면 아무것도 지우지 않는다", .enabled(if: hasAccess))
    func refuseStaleDeletion() async {
        let service = PhotoLibraryService()
        await service.load()
        let before = Set(service.assets.keys)
        await #expect(throws: CocoaError.self) {
            try await TrashManager().deleteFromLibrary(Array(before.prefix(1)) + ["사라진 사진"])
        }
        await service.load()
        #expect(Set(service.assets.keys) == before)
    }
}
