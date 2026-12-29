import Photos

@Observable
@MainActor
final class PermissionManager {
    private(set) var photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    var hasPhotoAccess: Bool {
        photoStatus == .authorized || photoStatus == .limited
    }

    func refresh() {
        photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestPhotoAccess() async {
        photoStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }
}
