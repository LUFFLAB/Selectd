import Foundation
import Photos

@Observable
@MainActor
final class TrashManager {
    private(set) var isDeleting = false

    /// 확인한 사진만 지운다. 하나라도 달라졌으면 아무것도 지우지 않는다.
    func deleteFromLibrary(_ ids: [String]) async throws {
        guard !isDeleting, !ids.isEmpty else { throw CocoaError(.userCancelled) }
        isDeleting = true
        defer { isDeleting = false }
        let current = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        let targets = (0..<current.count).map { current[$0] }
        guard Set(targets.map(\.localIdentifier)) == Set(ids),
              targets.allSatisfy({ $0.canPerform(.delete) })
        else { throw CocoaError(.fileWriteNoPermission) }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(current)
        }
    }
}
