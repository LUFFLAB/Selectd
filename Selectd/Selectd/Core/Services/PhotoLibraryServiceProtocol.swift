import Photos

@MainActor
protocol PhotoLibraryServiceProtocol: AnyObject {
    var assets: [PHAsset] { get }
    func fetchPhotos(from album: PhotoAlbum?) async
    func prefetchImages(for assets: [PHAsset], targetSize: CGSize)
    func stopPrefetchingImages(for assets: [PHAsset], targetSize: CGSize)
    func setFavorite(_ favorite: Bool, for asset: PHAsset) async throws -> Bool
    func add(_ assets: [PHAsset], to destinations: [AlbumDestination]) async throws -> AlbumAddition
    func undo(_ addition: AlbumAddition) async throws
}
