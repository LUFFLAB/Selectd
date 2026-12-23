import Photos
import UIKit

@Observable
@MainActor
final class PhotoLibraryService: NSObject, PHPhotoLibraryChangeObserver {
    enum ImageSize: CGFloat { case strip = 160, cell = 420, full = 1600 }

    private(set) var index = RollIndex()
    private(set) var assets: [String: PHAsset] = [:]
    private(set) var hasLoaded = false
    private(set) var revision = 0
    /// 보관함을 다 읽을 때마다 는다.
    private(set) var loads = 0
    /// 아는 동영상의 용량
    private(set) var sizes: [String: Int64] = [:]
    /// 최근에 찍은 것부터
    private(set) var lookAlikes: [LookAlikes] = []
    private(set) var hasSurveyed = false
    @ObservationIgnored private let survey = PhotoSurvey()

    @ObservationIgnored private let imageManager: PHCachingImageManager
    @ObservationIgnored private let small = PhotoLibraryService.cache(megabytes: 48)
    @ObservationIgnored private let large = PhotoLibraryService.cache(megabytes: 120)
    /// 흐린 미리보기라도 알아볼 크기로 화면에 나온 사진
    @ObservationIgnored private(set) var seen: Set<String> = []
    @ObservationIgnored private var warming: [String: PHImageRequestID] = [:]
    /// iCloud에서 기기로 받아 둔 사진
    @ObservationIgnored private var fetched: Set<String> = []
    @ObservationIgnored private var fetching: [String: (turn: UUID, request: PHImageRequestID)] = [:]
    @ObservationIgnored private var waiting: [String] = []

    init(images: PHCachingImageManager = PHCachingImageManager()) {
        imageManager = images
        super.init()
    }

    private static func cache(megabytes: Int) -> NSCache<NSString, UIImage> {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = megabytes * 1024 * 1024
        return cache
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in revision += 1 }
    }

    func refresh() { revision += 1 }

    func load() async {
        // 여러 장을 한꺼번에 바꾸면 알림이 연달아 온다.
        if hasLoaded { try? await Task.sleep(for: .milliseconds(120)) }
        guard !Task.isCancelled else { return }
        let (found, index, sizes, stale) = await Self.library(replacing: assets, survey: survey)
        guard !Task.isCancelled else { return }
        for id in stale {
            seen.remove(id)
            fetched.remove(id)
            for size in [ImageSize.strip, .cell, .full] { cache(size).removeObject(forKey: Self.key(id, size)) }
        }
        assets = found
        self.index = index
        self.sizes = sizes
        hasLoaded = true
        loads += 1
    }

    /// 홈에서 권할 동영상과 닮은 사진을 찾는다. 화면을 막지 않도록 다 읽은 뒤에 한다.
    func explore() async {
        if await survey.measure(assets), !Task.isCancelled { refresh() }
        let days = index.days.compactMap { index.rolls[$0] }
        await survey.lookAlikes(in: days, assets: assets) { [weak self] in self?.lookAlikes = $0 }
        if !Task.isCancelled { hasSurveyed = true }
    }

    @concurrent
    private static func library(replacing old: [String: PHAsset], survey: PhotoSurvey) async
        -> ([String: PHAsset], RollIndex, sizes: [String: Int64], stale: [String]) {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = .typeUserLibrary
        options.predicate = NSPredicate(format: "mediaType IN %@", [PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue])
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: options)
        var assets: [String: PHAsset] = [:]
        assets.reserveCapacity(result.count)
        var shots: [Shot] = []
        shots.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, stop in
            if Task.isCancelled { stop.pointee = true }
            assets[asset.localIdentifier] = asset
            shots.append(Shot(asset))
        }
        // 내용이 바뀌었거나 더는 접근할 수 없는 사진은 읽어 둔 그림도 버린다.
        let stale = old.filter { assets[$0.key] == nil || assets[$0.key]?.modificationDate != $0.value.modificationDate }.map(\.key)
        let sizes = await survey.sizes(of: assets)
        return (assets, RollIndex(shots, sizes: sizes), sizes, stale)
    }

    // MARK: - 사진 읽기

    private static func key(_ id: String, _ size: ImageSize) -> NSString { "\(id)#\(size.rawValue)" as NSString }
    private func cache(_ size: ImageSize) -> NSCache<NSString, UIImage> { size == .full ? large : small }

    /// 이미 읽어 둔 사진. 원하는 크기가 없으면 작은 크기라도 돌려준다.
    func cached(_ id: String, _ size: ImageSize) -> (image: UIImage, exact: Bool)? {
        if let image = cache(size).object(forKey: Self.key(id, size)) { return (image, true) }
        for other in [ImageSize.full, .cell, .strip] where other != size {
            if let image = cache(other).object(forKey: Self.key(id, other)) { return (image, other.rawValue > size.rawValue) }
        }
        return nil
    }

    /// 흐린 사진부터 차례로 나오고 선명한 사진이 마지막이다. 선명한 사진 없이 끝나면 받지 못한 것이다.
    /// 받는 쪽이 그만두면 요청도 멈춘다.
    func images(_ id: String, _ size: ImageSize) -> AsyncStream<(image: UIImage, final: Bool)> {
        AsyncStream { continuation in
            let request = request(id, size) { image, final in
                if let image { continuation.yield((image, final)) }
                if final { continuation.finish() }
            }
            guard let request else { return }
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in self?.cancel(request) }
            }
        }
    }

    /// 답은 언제나 `final`로 끝난다. 답이 오지 않는 길이 있으면 기다리는 화면이 흐린 채로 멈춘다.
    private func request(_ id: String, _ size: ImageSize, completion: @escaping (UIImage?, _ final: Bool) -> Void) -> PHImageRequestID? {
        guard let asset = assets[id] else {
            completion(nil, true)
            return nil
        }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        options.resizeMode = .fast
        let target = CGSize(width: size.rawValue, height: size.rawValue)
        return imageManager.requestImage(for: asset, targetSize: target, contentMode: .aspectFit, options: options) { [weak self] image, info in
            let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
            let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
            let failed = cancelled || info?[PHImageErrorKey] != nil
            Task { @MainActor [weak self] in
                // 그사이 사진 앱에서 편집했으면 편집 전 사진을 쓰지 않는다.
                guard let current = self?.assets[id], current.modificationDate == asset.modificationDate else {
                    completion(nil, true)
                    return
                }
                if !degraded, !failed, let image, let pixels = image.cgImage {
                    self?.cache(size).setObject(image, forKey: Self.key(id, size), cost: pixels.bytesPerRow * pixels.height)
                }
                failed ? completion(nil, true) : completion(image, !degraded)
            }
        }
    }

    func markSeen(_ id: String, _ size: ImageSize) {
        if size != .strip { seen.insert(id) }
    }

    private func cancel(_ request: PHImageRequestID) { imageManager.cancelImageRequest(request) }

    /// 곧 볼 사진만 미리 읽고, 지나간 요청은 멈춘다.
    func warm(_ ids: [String], _ size: ImageSize) {
        let wanted = Set(ids.map { "\($0)#\(size.rawValue)" })
        for (key, request) in warming where key.hasSuffix("#\(size.rawValue)") && !wanted.contains(key) {
            cancel(request)
            warming[key] = nil
        }
        for id in ids {
            let key = "\(id)#\(size.rawValue)"
            guard warming[key] == nil, cache(size).object(forKey: key as NSString) == nil else { continue }
            var finished = false
            let request = request(id, size) { [weak self] _, final in
                if final {
                    finished = true
                    self?.warming[key] = nil
                }
            }
            if !finished, let request { warming[key] = request }
        }
    }

    /// 한참 뒤에 볼 사진까지 iCloud에서 받아 둔다. 한 장에 0.4초쯤 걸려 보기 직전에 받으면 흐린 사진이 먼저 보인다.
    /// 받은 파일은 기기에 남으므로 메모리에는 올리지 않는다.
    func fetchAhead(_ ids: [String]) {
        let wanted = Set(ids)
        for (id, fetch) in fetching where !wanted.contains(id) {
            cancel(fetch.request)
            fetching[id] = nil
        }
        var added = fetched.union(fetching.keys)
        waiting = ids.filter { added.insert($0).inserted }
        fetchNext()
    }

    /// 한꺼번에 받으면 지금 보는 사진이 늦어지므로 가까운 순서대로 세 장씩만 받는다.
    private func fetchNext() {
        while fetching.count < 3, !waiting.isEmpty {
            let id = waiting.removeFirst()
            guard let asset = assets[id] else { continue }
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.resizeMode = .fast
            let side = ImageSize.full.rawValue
            let turn = UUID()
            let request = imageManager.requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit,
                                                     options: options) { [weak self] image, info in
                let arrived = image != nil && info?[PHImageErrorKey] == nil && info?[PHImageCancelledKey] as? Bool != true
                Task { @MainActor [weak self] in
                    guard let self, fetching[id]?.turn == turn else { return }
                    if arrived { fetched.insert(id) }
                    fetching[id] = nil
                    fetchNext()
                }
            }
            fetching[id] = (turn, request)
        }
    }

    // MARK: - 사진 보관함 바꾸기

    func setFavorite(_ favorite: Bool, for id: String) async throws {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil)
        guard let current = result.firstObject else { throw CocoaError(.fileNoSuchFile) }
        guard current.isFavorite != favorite else { return }
        guard current.canPerform(.properties) else { throw CocoaError(.fileWriteNoPermission) }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest(for: current).isFavorite = favorite
        }
    }

    /// 공유할 원본 파일. 하나라도 받지 못하면 일부만 보내지 않고 알린다.
    func originals(_ ids: [String]) async throws -> [URL] {
        let folder = URL.temporaryDirectory.appending(path: "share")
        try? FileManager.default.removeItem(at: folder)
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        var files: [URL] = []
        for (index, id) in ids.enumerated() {
            guard let asset = assets[id] else { throw CocoaError(.fileNoSuchFile) }
            let resources = PHAssetResource.assetResources(for: asset)
            let kinds: [PHAssetResourceType] = asset.mediaType == .video ? [.fullSizeVideo, .video] : [.fullSizePhoto, .photo]
            guard let resource = kinds.compactMap({ kind in resources.first { $0.type == kind } }).first else {
                throw CocoaError(.fileNoSuchFile)
            }
            let place = folder.appending(path: "\(index)")
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            let file = place.appending(path: resource.originalFilename)
            try await PHAssetResourceManager.default().writeData(for: resource, toFile: file, options: options)
            files.append(file)
        }
        return files
    }
}
