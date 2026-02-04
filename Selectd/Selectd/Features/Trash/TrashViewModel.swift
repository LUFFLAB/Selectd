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
    
    // Alert states
    var showDeleteConfirmation: Bool = false
    var showDeleteResult: Bool = false
    var deleteMessage: String = ""
    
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
        "\(selectedCount)장 선택됨"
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
        guard isEditMode else { return }
        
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
    
    func requestDelete() {
        showDeleteConfirmation = true
    }
    
    func permanentlyDeleteSelected() async {
        isDeleting = true
        defer { isDeleting = false }
        
        let assetsToDelete = photoService.fetchAssets(by: Array(selectedAssetIDs))
        let result = await trashManager.permanentlyDelete(assets: assetsToDelete)
        
        switch result {
        case .success(let count):
            // 결정 상태에서 제거
            decisionManager.removeDecisions(for: Array(selectedAssetIDs))
            
            // UI에서 제거
            trashedPhotoItems.removeAll { selectedAssetIDs.contains($0.id) }
            selectedAssetIDs.removeAll()
            isEditMode = false
            
            deleteMessage = "\(count)장의 사진이 영구적으로 삭제되었습니다."
            showDeleteResult = true
            
        case .failure(let error):
            deleteMessage = "삭제 중 오류가 발생했습니다: \(error.localizedDescription)"
            showDeleteResult = true
        }
    }
}
