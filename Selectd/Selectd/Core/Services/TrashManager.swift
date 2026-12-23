import Foundation
import Photos

@Observable
@MainActor
final class TrashManager {
    private(set) var isDeleting = false

    func deleteFromLibrary(_ targets: [PHAsset]) async throws {
        guard !isDeleting, !targets.isEmpty else { throw CocoaError(.userCancelled) }
        isDeleting = true
        defer { isDeleting = false }
        let ids = targets.map(\.localIdentifier)
        let current = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        guard current.count == ids.count,
              (0..<current.count).allSatisfy({ current[$0].canPerform(.delete) })
        else { throw CocoaError(.fileWriteNoPermission) }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(current)
        }
    }
}
