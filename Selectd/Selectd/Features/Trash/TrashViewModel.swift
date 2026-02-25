//
//  TrashViewModel.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Foundation
import Photos

/// TrashView의 비즈니스 로직과 상태를 관리하는 ViewModel
@Observable
@MainActor
final class TrashViewModel {
    private let photoService: PhotoLibraryService
    private let decisionManager: DecisionManager
    private let trashManager: TrashManager
    
    // MARK: - Published State
    
    private(set) var trashedPhotoItems: [PhotoItem] = []
    var selectedAssetIDs: Set<String> = []
    var isEditMode: Bool = false
    private(set) var isDeleting: Bool = false
    var selectedPhotoForViewing: PhotoItem? = nil
    
    // MARK: - Computed Properties
    
    var hasPhotos: Bool {
        !trashedPhotoItems.isEmpty
    }
    
    var hasSelection: Bool {
        !selectedAssetIDs.isEmpty
    }
    
    var selectedCount: Int {
        selectedAssetIDs.count
    }
    
    var isAllSelected: Bool {
        selectedAssetIDs.count == trashedPhotoItems.count
    }
    
    var selectionText: String {
        String(format: String(localized: "trash.selectedCount"), selectedCount)
    }
    
    // MARK: - Initialization
    
    init(
        photoService: PhotoLibraryService,
        decisionManager: DecisionManager,
        trashManager: TrashManager
    ) {
        self.photoService = photoService
        self.decisionManager = decisionManager
        self.trashManager = trashManager
    }
    
    // MARK: - Public Methods
    
    func loadTrashedPhotos() async {
        let trashedIDs = decisionManager.getTrashedAssetIDs()
        let assets = photoService.fetchAssets(by: trashedIDs)
        
        trashedPhotoItems = assets.map { asset in
            PhotoItem(asset: asset, decision: .trashed)
        }
    }
    
    func toggleEditMode() {
        isEditMode.toggle()
        if !isEditMode {
            selectedAssetIDs.removeAll()
        }
    }
    
    func handlePhotoTap(_ photoItem: PhotoItem) {
        guard isEditMode else {
            // 편집 모드가 아니면 fullscreen으로 보기
            selectedPhotoForViewing = photoItem
            return
        }
        
        if selectedAssetIDs.contains(photoItem.id) {
            selectedAssetIDs.remove(photoItem.id)
        } else {
            selectedAssetIDs.insert(photoItem.id)
        }
    }
    
    func toggleSelectAll() {
        if isAllSelected {
            selectedAssetIDs.removeAll()
        } else {
            selectedAssetIDs = Set(trashedPhotoItems.map { $0.id })
        }
    }
    
    func restoreSelected() {
        decisionManager.batchRestore(assetIDs: Array(selectedAssetIDs))
        
        trashedPhotoItems.removeAll { selectedAssetIDs.contains($0.id) }
        selectedAssetIDs.removeAll()
        isEditMode = false
    }
    
    func permanentlyDeleteSelected() async {
        isDeleting = true
        defer { isDeleting = false }
        
        let assetsToDelete = photoService.fetchAssets(by: Array(selectedAssetIDs))
        let result = await trashManager.permanentlyDelete(assets: assetsToDelete)
        
        switch result {
        case .success:
            // 결정 상태에서 제거
            decisionManager.removeDecisions(for: Array(selectedAssetIDs))
            
            trashedPhotoItems.removeAll { selectedAssetIDs.contains($0.id) }
            selectedAssetIDs.removeAll()
            isEditMode = false
            
        case .failure:
            break
        }
    }
}
