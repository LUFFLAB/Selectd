//
//  LibraryViewModel.swift
//  Selectd
//
//  Created by bishoe01 on 2/7/26.
//

import Foundation
import Photos

@Observable
@MainActor
final class LibraryViewModel {
    private let photoService: PhotoLibraryService
    private let decisionManager: DecisionManager
    
    private(set) var isLoading = false
    
    init(photoService: PhotoLibraryService, decisionManager: DecisionManager) {
        self.photoService = photoService
        self.decisionManager = decisionManager
    }
    
    // MARK: - Load All Categories
    
    func loadCategories() async -> [PhotoCategory] {
        return PhotoCategory.allCategories()
    }
    
    // MARK: - Category Photo Count
    
    func photoCount(for category: PhotoCategory) async -> Int {
        let photos = await filterPhotos(for: category.type)
        return photos.count
    }
    
    // MARK: - Filter Photos by Category
    
    func filterPhotos(for type: PhotoCategoryType) async -> [PhotoItem] {
        let allAssets = photoService.assets
        let calendar = Calendar.current
        let now = Date()
        
        switch type {
        case .today:
            return allAssets.compactMap { asset in
                guard let creationDate = asset.creationDate,
                      calendar.isDateInToday(creationDate) else { return nil }
                return PhotoItem(asset: asset, decision: decisionManager.getDecision(for: asset.localIdentifier))
            }
            
        case .recent:
            let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now)!
            return allAssets.compactMap { asset in
                guard let creationDate = asset.creationDate,
                      creationDate >= sevenDaysAgo else { return nil }
                return PhotoItem(asset: asset, decision: decisionManager.getDecision(for: asset.localIdentifier))
            }
            
        case .largeFiles:
            // 용량 큰 사진 (파일 사이즈 기준으로 정렬)
            let photosWithSize = allAssets.compactMap { asset -> (PhotoItem, Int64)? in
                guard let resources = PHAssetResource.assetResources(for: asset).first,
                      let fileSize = resources.value(forKey: "fileSize") as? Int64 else {
                    return nil
                }
                let photoItem = PhotoItem(asset: asset, decision: decisionManager.getDecision(for: asset.localIdentifier))
                return (photoItem, fileSize)
            }
            
            // 파일 크기 기준 내림차순 정렬 후 상위 100개
            return photosWithSize
                .sorted { $0.1 > $1.1 }
                .prefix(100)
                .map { $0.0 }
        }
    }
    
    func filterPhotos(for category: PhotoCategory) async -> [PhotoItem] {
        return await filterPhotos(for: category.type)
    }
}
