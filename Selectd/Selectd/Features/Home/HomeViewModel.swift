//
//  HomeViewModel.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Foundation
import Photos

/// HomeView의 비즈니스 로직과 상태를 관리하는 ViewModel
@Observable
@MainActor
final class HomeViewModel {
    private let photoService: PhotoLibraryService
    private let decisionManager: DecisionManager
    
    // MARK: - Published State
    
    private(set) var photoItems: [PhotoItem] = []
    private(set) var currentCardIndex: Int = 0
    private(set) var isLoading: Bool = false
    private(set) var albums: [PhotoAlbum] = []
    var selectedAlbum: PhotoAlbum = .allPhotos
    
    // MARK: - Computed Properties
    
    var hasPhotos: Bool {
        !photoItems.isEmpty
    }
    
    var isCompleted: Bool {
        currentCardIndex >= photoItems.count && hasPhotos
    }
    
    var progressText: String {
        guard hasPhotos else { return "" }
        return "\(currentCardIndex + 1) / \(photoItems.count)"
    }
    
    var visibleCardIndices: [Int] {
        guard hasPhotos else { return [] }
        guard currentCardIndex < photoItems.count else { return [] }
        
        let cardStackCount = 3
        let start = currentCardIndex
        let end = min(start + cardStackCount, photoItems.count)
        return Array(start ..< end)
    }
    
    // MARK: - Initialization
    
    init(photoService: PhotoLibraryService, decisionManager: DecisionManager) {
        self.photoService = photoService
        self.decisionManager = decisionManager
    }
    
    // MARK: - Public Methods
    
    func loadAlbums() async {
        await photoService.fetchAlbums()
        albums = photoService.albums
    }
    
    func selectAlbum(_ album: PhotoAlbum) async {
        // 폴더 변경시 이전 상태 초기화
        photoItems = []
        currentCardIndex = 0
        
        // 앨범 변경
        selectedAlbum = album
        
        // 새 사진 로드
        await loadPhotos()
    }
    
    func loadPhotos() async {
        isLoading = true
        defer { isLoading = false }
        
        await photoService.fetchPhotos(from: selectedAlbum)
        
        // PHAsset을 PhotoItem으로 변환, undecided인 것만 필터링
        photoItems = photoService.assets.compactMap { asset in
            let decision = decisionManager.getDecision(for: asset.localIdentifier)
            // 이미 결정된 사진(kept, trashed) 제외
            if decision == .undecided {
                return PhotoItem(asset: asset, decision: decision)
            } else {
                return nil
            }
        }
        
        // 항상 첫 번째 카드부터 시작
        currentCardIndex = 0
    }
    
    func handleSwipeLeft(at index: Int) {
        guard index < photoItems.count else { return }
        
        let photoItem = photoItems[index]
        decisionManager.recordDecision(for: photoItem.id, decision: .kept)
        moveToNextCard()
    }
    
    func handleSwipeRight(at index: Int) {
        guard index < photoItems.count else { return }
        
        let photoItem = photoItems[index]
        decisionManager.recordDecision(for: photoItem.id, decision: .trashed)
        moveToNextCard()
    }
    
    func resetAndReload() {
        currentCardIndex = 0
        decisionManager.resetAllDecisions()
        Task {
            await loadPhotos()
        }
    }
    
    func scaleForCard(at index: Int) -> CGFloat {
        let position = index - currentCardIndex
        return 1.0 - (CGFloat(position) * 0.05)
    }
    
    func offsetForCard(at index: Int) -> CGFloat {
        let position = index - currentCardIndex
        return CGFloat(position) * 10
    }
    
    // MARK: - Private Methods
    
    private func moveToNextCard() {
        currentCardIndex += 1
        decisionManager.moveToNext()
    }
}
