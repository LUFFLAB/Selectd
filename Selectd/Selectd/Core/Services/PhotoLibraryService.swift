import Photos
import UIKit

@Observable
@MainActor
final class PhotoLibraryService: NSObject, PhotoLibraryServiceProtocol, PHPhotoLibraryChangeObserver {
    private(set) var assets: [PHAsset] = []
    private(set) var moments: [Moment] = []
    private(set) var albums: [PhotoAlbum] = []
    private(set) var filedIDs: Set<String> = []
    private(set) var revision = 0
    private(set) var hasLoaded = false
    private(set) var contentRevision = 0
    private(set) var accessRevision = 0
    private let imageManager = PHCachingImageManager()
    private let thumbnails: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 12 * 1024 * 1024
        cache.countLimit = 48
        return cache
    }()

    func preview(for asset: PHAsset) -> UIImage? {
        thumbnails.object(forKey: asset.localIdentifier as NSString)
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in revision += 1 }
    }

    func refresh() { revision += 1 }

    func fetchPhotos(from album: PhotoAlbum? = nil) async {
        let result = await Self.media(in: album)
        guard !Task.isCancelled else { return }
        let groups = await Self.moments(in: result)
        guard !Task.isCancelled else { return }
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
            let accessible = Set(result.map(\.localIdentifier))
            if assets.contains(where: { !accessible.contains($0.localIdentifier) }) {
                accessRevision += 1
            }
        }
        thumbnails.removeAllObjects()
        moments = groups
        assets = result
        hasLoaded = true
        contentRevision += 1
    }

    @concurrent
    private static func moments(in assets: [PHAsset]) async -> [Moment] {
        Moment.plan(assets.compactMap { asset in
            guard asset.mediaType == .image else { return nil }
            return Moment.Shot(id: asset.localIdentifier, date: asset.creationDate,
                               screenshot: asset.mediaSubtypes.contains(.photoScreenshot))
        })
    }

    @concurrent
    static func media(in album: PhotoAlbum?) async -> [PHAsset] {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = .typeUserLibrary
        options.predicate = NSPredicate(format: "mediaType IN %@", [PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue])
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let results: PHFetchResult<PHAsset>
        if let album {
            results = PHAsset.fetchAssets(in: album.assetCollection, options: options)
        } else {
            results = PHAsset.fetchAssets(with: options)
        }
        return (0..<results.count).map { results[$0] }
    }

    func fetchAlbums() async {
        let result = await Self.albumIndex()
        guard !Task.isCancelled else { return }
        albums = result.albums
        if filedIDs != result.filed {
            filedIDs = result.filed
            contentRevision += 1
        }
    }

    @concurrent
    private static func albumIndex() async -> (albums: [PhotoAlbum], filed: Set<String>) {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = .typeUserLibrary
        options.predicate = NSPredicate(format: "mediaType IN %@", [PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue])
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var albums: [PhotoAlbum] = []
        var filed: Set<String> = []
        for type in [PHAssetCollectionType.album, .smartAlbum] {
            let collections = PHAssetCollection.fetchAssetCollections(with: type, subtype: .any, options: nil)
            for index in 0..<collections.count {
                if Task.isCancelled { return ([], []) }
                let collection = collections[index]
                guard ![.smartAlbumUserLibrary, .smartAlbumAllHidden].contains(collection.assetCollectionSubtype) else { continue }
                let members = PHAsset.fetchAssets(in: collection, options: options)
                guard let cover = members.firstObject else { continue }
                albums.append(PhotoAlbum(
                    title: collection.localizedTitle ?? String(localized: "album.defaultName"),
                    assetCollection: collection, cover: cover, photoCount: members.count
                ))
                if collection.assetCollectionSubtype == .albumRegular {
                    for item in 0..<members.count { filed.insert(members[item].localIdentifier) }
                }
            }
        }
        return (albums, filed)
    }

    // 보여주기위한 썸네일 제조
    func loadThumbnail(
        for asset: PHAsset,
        targetSize: CGSize = CGSize(width: 200, height: 200),
        onUpdate: @escaping (UIImage?) -> Void
    ) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic // 저화질 → 고화질 순서
        options.isNetworkAccessAllowed = true

        imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            Task { @MainActor in
                onUpdate(image)
            }
        }
    }

    func loadCardImage(
        for asset: PHAsset,
        targetSize: CGSize,
        completion: @escaping (UIImage?, Bool) -> Void
    ) -> PHImageRequestID {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        options.isSynchronous = false
        let small = max(targetSize.width, targetSize.height) <= 320
        let revision = contentRevision
        let key = asset.localIdentifier

        return imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { [weak self] image, info in
            let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
            Task { @MainActor [weak self] in
                if small, !isDegraded, let image, let pixels = image.cgImage, self?.contentRevision == revision {
                    self?.thumbnails.setObject(image, forKey: key as NSString, cost: pixels.bytesPerRow * pixels.height)
                }
                completion(image, isDegraded)
            }
        }
    }

    func cancelImageRequest(_ requestID: PHImageRequestID) {
        imageManager.cancelImageRequest(requestID)
    }

    // 다음 카드이미지 프리페치
    func prefetchImages(for assets: [PHAsset], targetSize: CGSize) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        imageManager.startCachingImages(for: assets, targetSize: targetSize,
                                        contentMode: .aspectFill, options: options)
    }

    func stopPrefetchingImages(for assets: [PHAsset], targetSize: CGSize) {
        imageManager.stopCachingImages(for: assets, targetSize: targetSize,
                                       contentMode: .aspectFill, options: nil)
    }

    func setFavorite(_ favorite: Bool, for asset: PHAsset) async throws -> Bool {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: [asset.localIdentifier], options: nil)
        guard let current = result.firstObject else { throw CocoaError(.fileNoSuchFile) }
        guard current.isFavorite != favorite else { return false }
        guard current.canPerform(.properties) else { throw CocoaError(.fileWriteNoPermission) }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest(for: current).isFavorite = favorite
        }
        return true
    }

    func deleteAlbum(_ album: PhotoAlbum) async throws {
        guard album.canDelete else { throw CocoaError(.userCancelled) }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.deleteAssetCollections([album.assetCollection] as NSArray)
        }
    }
}
