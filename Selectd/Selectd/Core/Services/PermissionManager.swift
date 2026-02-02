//
//  PermissionManager.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import Photos

@Observable
@MainActor
final class PermissionManager {
    private(set) var photoStatus: PHAuthorizationStatus = .notDetermined

    var hasPhotoAccess: Bool {
        photoStatus == .authorized || photoStatus == .limited
    }

    init() {
        photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestPhotoAccess() async {
        photoStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }
}
