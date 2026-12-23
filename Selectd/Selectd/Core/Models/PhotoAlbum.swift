import Foundation
import Photos

nonisolated struct PhotoAlbum: Identifiable, Equatable {
    let title: String
    let assetCollection: PHAssetCollection
    let cover: PHAsset
    let photoCount: Int

    var id: String { assetCollection.localIdentifier }
    var canDelete: Bool {
        assetCollection.assetCollectionSubtype == .albumRegular && assetCollection.canPerform(.delete)
    }

    static func == (lhs: PhotoAlbum, rhs: PhotoAlbum) -> Bool {
        lhs.id == rhs.id
    }
}
