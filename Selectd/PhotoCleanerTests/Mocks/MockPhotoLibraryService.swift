import Photos
@testable import PhotoCleaner

@MainActor
final class MockPhotoLibraryService: PhotoLibraryServiceProtocol {
    var assets: [PHAsset] = []
    var prefetchCalledAssets: [[PHAsset]] = []
    var fetchPhotosCalled = false
    var stubbedPhotos: [PHAsset] = []
    var addCalls: [(assetIDs: [String], albumIDs: [AlbumDestination.ID])] = []
    var addResult: Result<AlbumAddition, Error> = .failure(CocoaError(.fileWriteUnknown))
    var undoneAdditions: [AlbumAddition] = []

    func fetchPhotos(from album: PhotoAlbum?) async {
        fetchPhotosCalled = true
        assets = stubbedPhotos
    }

    func prefetchImages(for assets: [PHAsset], targetSize: CGSize) {
        prefetchCalledAssets.append(assets)
    }

    func stopPrefetchingImages(for assets: [PHAsset], targetSize: CGSize) {}
    func setFavorite(_ favorite: Bool, for asset: PHAsset) async throws -> Bool { true }

    func add(_ assets: [PHAsset], to destinations: [AlbumDestination]) async throws -> AlbumAddition {
        addCalls.append((assets.map(\.localIdentifier), destinations.map(\.id)))
        return try addResult.get()
    }

    func undo(_ addition: AlbumAddition) async throws {
        undoneAdditions.append(addition)
    }
}
