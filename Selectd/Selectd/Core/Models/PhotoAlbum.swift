//
//  PhotoAlbum.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Photos
import Foundation

/// 사진 앨범 정보
struct PhotoAlbum: Identifiable, Equatable {
    let id: String
    let title: String
    let assetCollection: PHAssetCollection?
    let photoCount: Int
    
    init(id: String, title: String, assetCollection: PHAssetCollection? = nil, photoCount: Int = 0) {
        self.id = id
        self.title = title
        self.assetCollection = assetCollection
        self.photoCount = photoCount
    }
    
    static func == (lhs: PhotoAlbum, rhs: PhotoAlbum) -> Bool {
        lhs.id == rhs.id
    }
    
    // 전체 사진 (기본)
    static let allPhotos = PhotoAlbum(
        id: "all_photos",
        title: "모든 사진",
        assetCollection: nil,
        photoCount: 0
    )
}
