//
//  MockPhotoLibraryService.swift
//  PhotoCleanerTests
//
//  Created by bishoe01 on 3/4/26.
//

import Foundation
import Photos
import UIKit
@testable import PhotoCleaner

@Observable
@MainActor
final class MockPhotoLibraryService: PhotoLibraryServiceProtocol {

    // MARK: - Protocol Properties

    var assets: [PHAsset] = []
    var albums: [PhotoAlbum] = []

    // MARK: - Call Tracking

    var prefetchCalledAssets: [[PHAsset]] = []
    var stopPrefetchCalledAssets: [[PHAsset]] = []
    var fetchPhotosCalled: Bool = false
    var fetchAlbumsCalled: Bool = false

    // MARK: - Stubs

    var stubbedPhotos: [PHAsset] = []
    var stubbedAlbums: [PhotoAlbum] = []
    var stubbedImage: UIImage? = UIImage(systemName: "photo")
    var stubbedCreatedAlbum: PhotoAlbum = PhotoAlbum(
        id: "mock-album",
        title: "Mock Album",
        assetCollection: nil,
        photoCount: 0,
        type: .userAlbum
    )

    // MARK: - PhotoLibraryServiceProtocol

    func fetchPhotos(from album: PhotoAlbum?) async {
        fetchPhotosCalled = true
        assets = stubbedPhotos
    }

    func fetchAlbums() async {
        fetchAlbumsCalled = true
        albums = stubbedAlbums
    }

    func prefetchImages(for assets: [PHAsset], targetSize: CGSize) {
        prefetchCalledAssets.append(assets)
    }

    func stopPrefetchingImages(for assets: [PHAsset], targetSize: CGSize) {
        stopPrefetchCalledAssets.append(assets)
    }

    func fetchAsset(by localIdentifier: String) -> PHAsset? {
        stubbedPhotos.first { $0.localIdentifier == localIdentifier }
    }

    func addAssetToAlbum(asset: PHAsset, album: PhotoAlbum) async throws {}

    func markAsFavorite(asset: PHAsset) async throws {}

    func unmarkAsFavorite(asset: PHAsset) async throws {}

    func removeAssetFromAlbum(asset: PHAsset, album: PhotoAlbum) async throws {}

    func createAlbum(title: String) async throws -> PhotoAlbum {
        stubbedCreatedAlbum
    }

    func deleteAlbum(_ album: PhotoAlbum) async throws {}
}
