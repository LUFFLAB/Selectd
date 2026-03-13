//
//  PhotoLibraryService.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import Photos
import UIKit

@Observable
@MainActor
final class PhotoLibraryService: PhotoLibraryServiceProtocol {
    private(set) var assets: [PHAsset] = []
    private(set) var albums: [PhotoAlbum] = []
    private let imageManager = PHCachingImageManager()

    func fetchAlbums() async {
        var fetchedAlbums: [PhotoAlbum] = []
        
        // 기본 앨범
        let allPhotosCount = PHAsset.fetchAssets(with: .image, options: nil).count
        fetchedAlbums.append(PhotoAlbum(
            id: "all_photos",
            title: String(localized: "album.allPhotos"),
            assetCollection: nil,
            photoCount: allPhotosCount,
            type: .allPhotos
        ))
        
        // 스마트 앨범 (시스템 관리, 수동 편집 불가)
        let smartAlbums = PHAssetCollection.fetchAssetCollections(
            with: .smartAlbum,
            subtype: .any,
            options: nil
        )
        
        smartAlbums.enumerateObjects { collection, _, _ in
            let count = PHAsset.fetchAssets(in: collection, options: nil).count
            if count > 0 {
                fetchedAlbums.append(PhotoAlbum(
                    id: collection.localIdentifier,
                    title: collection.localizedTitle ?? String(localized: "album.defaultName"),
                    assetCollection: collection,
                    photoCount: count,
                    type: .smartAlbum
                ))
            }
        }
        
        // 사용자 생성 앨범 (수동 편집 가능)
        let userAlbums = PHAssetCollection.fetchAssetCollections(
            with: .album,
            subtype: .any,
            options: nil
        )
        
        userAlbums.enumerateObjects { collection, _, _ in
            let count = PHAsset.fetchAssets(in: collection, options: nil).count
            if count > 0 {
                // 공유 앨범인지 확인
                let isShared = collection.assetCollectionSubtype == .albumCloudShared
                
                fetchedAlbums.append(PhotoAlbum(
                    id: collection.localIdentifier,
                    title: collection.localizedTitle ?? String(localized: "album.defaultName"),
                    assetCollection: collection,
                    photoCount: count,
                    type: isShared ? .sharedAlbum : .userAlbum
                ))
            }
        }
        
        albums = fetchedAlbums
    }

    // 사진 가져오기 (전체 또는 특정 앨범)
    func fetchPhotos(from album: PhotoAlbum? = nil) async {
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        let fetchResult: PHFetchResult<PHAsset>
        
        if let album = album, let collection = album.assetCollection {
            // 특정 앨범에서 가져오기
            fetchResult = PHAsset.fetchAssets(in: collection, options: fetchOptions)
        } else {
            // 모든 사진 가져오기
            fetchResult = PHAsset.fetchAssets(with: .image, options: fetchOptions)
        }

        var fetchedAssets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            fetchedAssets.append(asset)
        }

        assets = fetchedAssets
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
    
    // 카드뷰용 고해상도 이미지 로드
    func loadFullSizeImage(
        for asset: PHAsset,
        targetSize: CGSize,
        completion: @escaping (UIImage?) -> Void
    ) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.isSynchronous = false

        imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            Task { @MainActor in
                completion(image)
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

        return imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, info in
            let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
            Task { @MainActor in completion(image, isDegraded) }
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
    
    // 특정 ID로 PHAsset 찾기
    func fetchAsset(by localIdentifier: String) -> PHAsset? {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)
        return result.firstObject
    }
    
    // 여러 ID로 PHAsset 배열 찾기
    func fetchAssets(by localIdentifiers: [String]) -> [PHAsset] {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        return assets
    }
    
    // 사진을 특정 앨범으로 이동 (실제로는 앨범에 추가)
    func addAssetToAlbum(asset: PHAsset, album: PhotoAlbum) async throws {
        guard let collection = album.assetCollection else {
            throw PhotoLibraryError.invalidAlbum
        }
        
        try await PHPhotoLibrary.shared().performChanges {
            guard let albumChangeRequest = PHAssetCollectionChangeRequest(for: collection) else {
                return
            }
            albumChangeRequest.addAssets([asset] as NSArray)
        }
    }
    
    // 사진에 즐겨찾기 마킹
    func markAsFavorite(asset: PHAsset) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetChangeRequest(for: asset)
            request.isFavorite = true
        }
    }
    
    // 즐겨찾기 해제
    func unmarkAsFavorite(asset: PHAsset) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetChangeRequest(for: asset)
            request.isFavorite = false
        }
    }
    
    // 앨범에서 사진 제거
    func removeAssetFromAlbum(asset: PHAsset, album: PhotoAlbum) async throws {
        guard let collection = album.assetCollection else {
            throw PhotoLibraryError.invalidAlbum
        }
        
        try await PHPhotoLibrary.shared().performChanges {
            guard let albumChangeRequest = PHAssetCollectionChangeRequest(for: collection) else {
                return
            }
            albumChangeRequest.removeAssets([asset] as NSArray)
        }
    }
    
    // 앨범 삭제
    func deleteAlbum(_ album: PhotoAlbum) async throws {
        guard let collection = album.assetCollection else {
            throw PhotoLibraryError.invalidAlbum
        }
        
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.deleteAssetCollections([collection] as NSArray)
        }
    }
    
    // 새 앨범 생성
    func createAlbum(title: String) async throws -> PhotoAlbum {
        var localIdentifier: String?
        
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            localIdentifier = request.placeholderForCreatedAssetCollection.localIdentifier
        }
        
        guard let identifier = localIdentifier else {
            throw PhotoLibraryError.albumCreationFailed
        }
        
        // 생성된 앨범 가져오기
        let fetchResult = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [identifier], options: nil)
        guard let collection = fetchResult.firstObject else {
            throw PhotoLibraryError.albumCreationFailed
        }
        
        // 생성된 앨범을 PhotoAlbum으로 변환
        let count = PHAsset.fetchAssets(in: collection, options: nil).count
        return PhotoAlbum(
            id: collection.localIdentifier,
            title: title,
            assetCollection: collection,
            photoCount: count,
            type: .userAlbum
        )
    }
}

enum PhotoLibraryError: Error {
    case invalidAlbum
    case permissionDenied
    case albumCreationFailed
}
