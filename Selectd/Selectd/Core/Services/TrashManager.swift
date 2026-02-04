//
//  TrashManager.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Foundation
import Photos

/// 임시 삭제된 사진의 영구 삭제를 처리하는 서비스
@Observable
@MainActor
final class TrashManager {
    private(set) var isDeleting: Bool = false
    private(set) var lastError: Error?
    
    /// 선택된 사진들을 영구 삭제
    func permanentlyDelete(assets: [PHAsset]) async -> Result<Int, Error> {
        isDeleting = true
        lastError = nil
        
        defer { isDeleting = false }
        
        return await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }) { success, error in
                Task { @MainActor in
                    if success {
                        continuation.resume(returning: .success(assets.count))
                    } else if let error = error {
                        self.lastError = error
                        continuation.resume(returning: .failure(error))
                    } else {
                        let unknownError = NSError(
                            domain: "TrashManager",
                            code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "Unknown error occurred"]
                        )
                        self.lastError = unknownError
                        continuation.resume(returning: .failure(unknownError))
                    }
                }
            }
        }
    }
    
    /// 삭제 가능 여부 확인
    func canDelete() -> Bool {
        PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized
    }
}
