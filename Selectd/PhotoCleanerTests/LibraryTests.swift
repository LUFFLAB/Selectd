import ImageIO
import Photos
import SwiftUI
import Testing
@testable import PhotoCleaner

/// 사진을 더하는 검사가 있어 차례대로 돌린다.
@Suite("사진 보관함 읽기", .serialized)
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

    @Test("홈의 표지는 사진을 직접 본 것으로 기록하지 않는다", .enabled(if: hasAccess))
    func homeCovers() async throws {
        let photos = PhotoLibraryService()
        await photos.load()
        let ids = photos.assets.values.filter { $0.mediaType == .image }.prefix(3).map(\.localIdentifier)
        try #require(ids.count == 3)
        let box = Sandbox()
        let model = FeedModel(decisions: box.open(), seen: photos.seen, defaults: box.defaults)
        model.update(RollIndex(ids.map { Shot(id: $0, date: noon) }))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let home = HomeView(model: model, active: true, open: { _, _, _ in }, go: { _ in }, openCalendar: {})
            .environment(photos).environment(model.decisions).environment(PlaceNames(defaults: box.defaults))
        window.rootViewController = UIHostingController(rootView: home)
        window.isHidden = false
        defer { window.isHidden = true }
        for _ in 0..<40 where !ids.allSatisfy({ photos.cached($0, .cell)?.exact == true }) {
            try await Task.sleep(for: .milliseconds(100))
        }
        try #require(ids.allSatisfy { photos.cached($0, .cell)?.exact == true })
        #expect(ids.allSatisfy { photos.seen.photo($0) == nil })
        #expect(!model.trash())
    }

    private func add(_ date: Date, isScreenshot: Bool) async throws -> PHAsset {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 80)).image { $0.fill(CGRect(x: 0, y: 0, width: 40, height: 80)) }
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        let exif = isScreenshot ? [kCGImagePropertyExifUserComment: "Screenshot"] : [:]
        CGImageDestinationAddImage(file, try #require(picture.cgImage), [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        #expect(CGImageDestinationFinalize(file))
        nonisolated(unsafe) var id: String?
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
            request?.creationDate = date
            id = request?.placeholderForCreatedAsset?.localIdentifier
        }
        let added = try #require(id)
        return try #require(PHAsset.fetchAssets(withLocalIdentifiers: [added], options: nil).firstObject)
    }

    @Test("위젯은 지난해 오늘의 일반 사진을 띄우고 스크린샷과 이미 정한 사진은 띄우지 않는다", .enabled(if: hasAccess))
    func widgetDeck() async throws {
        let box = Sandbox()
        let decisions = box.open()
        let calendar = Calendar.current
        let today = try #require(calendar.date(from: DateComponents(year: 2024, month: 5, day: 5, hour: 12)))
        let past = try #require(calendar.date(byAdding: .year, value: -1, to: today))
        let photo = try await add(past, isScreenshot: false)
        let screenshot = try await add(past, isScreenshot: true)
        try #require(screenshot.mediaSubtypes.contains(.photoScreenshot))
        let deck = try #require(Deck.next(decisions, today: today))
        #expect(calendar.isDate(deck.day, inSameDayAs: past))
        #expect(deck.photos.contains(photo))
        #expect(!deck.photos.contains(screenshot))
        decisions.keep(deck.photos.map(\.localIdentifier))
        let next = try #require(Deck.next(decisions, today: today))
        #expect(!calendar.isDate(next.day, inSameDayAs: past))
    }

    /// iPhone SE와 17 Pro의 세 크기. iOS가 받는 넓이는 SE의 작은 위젯이 거부될 때 기록에 남은 값(146pt에 642×584)으로 셈했다.
    @Test("위젯에 그릴 사진은 어느 크기에서나 iOS가 받는 넓이를 넘지 않고 흐리지도 않다", .enabled(if: hasAccess),
          arguments: [CGSize(width: 146, height: 146), CGSize(width: 319, height: 146), CGSize(width: 319, height: 322),
                      CGSize(width: 170, height: 170), CGSize(width: 364, height: 170), CGSize(width: 364, height: 382)])
    func widgetPicture(size: CGSize) async throws {
        let photos = PhotoLibraryService()
        await photos.load()
        let asset = try #require(photos.assets.values.first { $0.mediaType == .image && min($0.pixelWidth, $0.pixelHeight) >= 1000 })
        let image = try #require(await WidgetPicture.fetch(asset, for: size)?.image.cgImage)
        #expect(Double(image.width * image.height) <= size.width * size.height * 17.6)
        #expect(Double(max(image.width, image.height)) >= min(size.width, size.height) * 2)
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
