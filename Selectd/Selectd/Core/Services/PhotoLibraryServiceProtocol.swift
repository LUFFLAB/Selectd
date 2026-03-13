//
//  PhotoLibraryServiceProtocol.swift
//  Selectd
//
//  Created by bishoe01 on 3/4/26.
//

import Photos

protocol PhotoLibraryServiceProtocol: AnyObject {
    var assets: [PHAsset] { get }
    var albums: [PhotoAlbum] { get }

    func fetchPhotos(from album: PhotoAlbum?) async
    func fetchAlbums() async
    func prefetchImages(for assets: [PHAsset], targetSize: CGSize)
    func stopPrefetchingImages(for assets: [PHAsset], targetSize: CGSize)
    func fetchAsset(by localIdentifier: String) -> PHAsset?
    func addAssetToAlbum(asset: PHAsset, album: PhotoAlbum) async throws
    func markAsFavorite(asset: PHAsset) async throws
    func unmarkAsFavorite(asset: PHAsset) async throws
    func removeAssetFromAlbum(asset: PHAsset, album: PhotoAlbum) async throws
    func createAlbum(title: String) async throws -> PhotoAlbum
    func deleteAlbum(_ album: PhotoAlbum) async throws
}
