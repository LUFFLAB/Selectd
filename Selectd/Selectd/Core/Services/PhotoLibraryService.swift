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
final class PhotoLibraryService {
    private(set) var assets: [PHAsset] = []
    private let imageManager = PHCachingImageManager()

    // 사진가져오기
    func fetchPhotos() async {
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        let fetchResult = PHAsset.fetchAssets(with: .image, options: fetchOptions)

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
}
