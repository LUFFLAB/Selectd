import Photos
import SwiftUI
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

    @Observable
    final class Menu { var tab = 0 }

    private struct Tabs: View {
        @Bindable var menu: Menu
        let id: String
        var body: some View {
            TabView(selection: $menu.tab) {
                Tab("사진", systemImage: "photo", value: 0) { ShotImage(id: id, size: .full) }
                Tab("다른 메뉴", systemImage: "gearshape", value: 1) { Text(verbatim: "") }
            }
        }
    }

    /// 첫 요청이 늦거나 끊긴 뒤 두 번째 요청에만 선명한 사진을 준다.
    nonisolated final class SlowImages: PHCachingImageManager, @unchecked Sendable {
        enum First { case never, broken }
        let first: First
        private(set) var asked: Int32 = 0

        init(first: First) { self.first = first }

        override func requestImage(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode,
                                   options: PHImageRequestOptions?, resultHandler: @escaping (UIImage?, [AnyHashable: Any]?) -> Void) -> PHImageRequestID {
            asked += 1
            if asked > 1 {
                resultHandler(UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }, nil)
            } else if first == .broken {
                resultHandler(nil, [PHImageErrorKey: CocoaError(.coderReadCorrupt)])
            }
            return asked
        }

        override func cancelImageRequest(_ requestID: PHImageRequestID) {}
    }

    @Test("받는 도중 다른 메뉴에 다녀오거나 받다가 끊겨도 흐린 채로 멈추지 않는다", .enabled(if: hasAccess),
          arguments: [SlowImages.First.never, .broken])
    func sharpensInTheEnd(first: SlowImages.First) async throws {
        let images = SlowImages(first: first)
        let photos = PhotoLibraryService(images: images)
        await photos.load()
        let id = try #require(photos.assets.values.first { $0.mediaType == .image }?.localIdentifier)
        let menu = Menu()
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Tabs(menu: menu, id: id).environment(photos))
        window.isHidden = false
        try await Task.sleep(for: .milliseconds(300))
        #expect(images.asked == 1)
        #expect(photos.cached(id, .full) == nil)
        if first == .never {
            menu.tab = 1
            try await Task.sleep(for: .milliseconds(700))
            menu.tab = 0
        }
        for _ in 0..<40 where photos.cached(id, .full) == nil { try await Task.sleep(for: .milliseconds(100)) }
        #expect(photos.cached(id, .full)?.exact == true)
    }

    @Test("앞 사진 뒤나 정리 화면 아래에 가려진 사진은 드러나기 전까지 버릴 수 없다", .enabled(if: hasAccess), arguments: [false, true])
    func hiddenPhotoIsNotSeen(isCovered: Bool) async throws {
        let photos = PhotoLibraryService()
        await photos.load()
        let id = try #require(photos.assets.values.first { $0.mediaType == .image }?.localIdentifier)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let view = { ShotImage(id: id, size: .cell, isShown: $0).environment(\.isCovered, $1).environment(photos) }
        let host = UIHostingController(rootView: view(isCovered, isCovered))
        window.rootViewController = host
        window.isHidden = false
        for _ in 0..<40 where photos.cached(id, .cell)?.exact != true { try await Task.sleep(for: .milliseconds(100)) }
        #expect(photos.cached(id, .cell)?.exact == true)
        #expect(photos.seen.photo(id) == nil)
        host.rootView = view(true, false)
        for _ in 0..<40 where photos.seen.photo(id) == nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(photos.seen.photo(id) != nil)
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
