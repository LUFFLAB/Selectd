//
//  PhotoItem.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Photos
import Foundation

/// PHAsset & 메타데이터 관리
struct PhotoItem: Identifiable, Equatable {
    let id: String
    let asset: PHAsset
    var decision: PhotoDecision
    
    init(asset: PHAsset, decision: PhotoDecision = .undecided) {
        self.id = asset.localIdentifier
        self.asset = asset
        self.decision = decision
    }
    
    static func == (lhs: PhotoItem, rhs: PhotoItem) -> Bool {
        lhs.id == rhs.id
    }
}
