//
//  PhotoAlbum.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Photos
import Foundation

/// 앨범 타입
enum PhotoAlbumType {
    case allPhotos      // 모든 사진
    case smartAlbum     // 시스템 스마트 앨범 (수동 편집 불가)
    case userAlbum      // 사용자 생성 앨범 (수동 편집 가능)
    case sharedAlbum    // 공유 앨범 (삭제 불가)
}

/// 사진 앨범 정보
struct PhotoAlbum: Identifiable, Equatable {
    let id: String
    let title: String
    let assetCollection: PHAssetCollection?
    let photoCount: Int
    let type: PhotoAlbumType
    
    init(id: String, title: String, assetCollection: PHAssetCollection? = nil, photoCount: Int = 0, type: PhotoAlbumType = .userAlbum) {
        self.id = id
        self.title = title
        self.assetCollection = assetCollection
        self.photoCount = photoCount
        self.type = type
    }
    
    /// 폴더 이동이 가능한 앨범인지 확인
    var canMovePhotosTo: Bool {
        type == .userAlbum || type == .sharedAlbum
    }
    
    /// 앨범 삭제가 가능한지 확인
    var canDelete: Bool {
        type == .userAlbum
    }
    
    static func == (lhs: PhotoAlbum, rhs: PhotoAlbum) -> Bool {
        lhs.id == rhs.id
    }
    
    // 전체 사진 (기본)
    static let allPhotos = PhotoAlbum(
        id: "all_photos",
        title: String(localized: "album.allPhotos"),
        assetCollection: nil,
        photoCount: 0,
        type: .allPhotos
    )
}
