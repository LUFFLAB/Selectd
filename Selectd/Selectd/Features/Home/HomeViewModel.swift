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
    private let photoService: any PhotoLibraryServiceProtocol
    private let decisionManager: DecisionManager
    private let reviewManager: ReviewRequestManager
    
    // MARK: - Published State
    
    private(set) var photoItems: [PhotoItem] = []
    private(set) var currentCardIndex: Int = 0
    private(set) var isLoading: Bool = false
    private(set) var albums: [PhotoAlbum] = []
    private(set) var totalPhotosInAlbum: Int = 0
    var selectedAlbum: PhotoAlbum = .allPhotos
    var showMoveToAlbumSheet: Bool = false

    // MARK: - Computed Properties

    var hasPhotos: Bool {
        !photoItems.isEmpty
    }

    /// 앨범에 사진은 있지만 모두 이미 결정된 상태
    var isAllReviewed: Bool {
        photoItems.isEmpty && totalPhotosInAlbum > 0
    }

    var isCompleted: Bool {
        currentCardIndex >= photoItems.count && hasPhotos
    }
    
    var progressText: String {
        guard hasPhotos else { return "" }
        let current = min(currentCardIndex + 1, photoItems.count)
        return "\(current) / \(photoItems.count)"
    }
    
    var visibleCardIndices: [Int] {
        guard hasPhotos else { return [] }
        guard currentCardIndex < photoItems.count else { return [] }
        
        let cardStackCount = 3
        let start = currentCardIndex
        let end = min(start + cardStackCount, photoItems.count)
        return Array(start ..< end)
    }
    
    var canUndo: Bool {
        decisionManager.canUndo && currentCardIndex > 0
    }
    
    // 썸네일 4장 출력
    var upcomingPhotos: [PhotoItem] {
        guard hasPhotos else { return [] }
        let start = currentCardIndex + 1
        let end = min(start + 4, photoItems.count)
        guard start < photoItems.count else { return [] }
        return Array(photoItems[start ..< end])
    }
    
    // MARK: - Initialization
    
    init(
        photoService: any PhotoLibraryServiceProtocol,
        decisionManager: DecisionManager,
        reviewManager: ReviewRequestManager
    ) {
        self.photoService = photoService
        self.decisionManager = decisionManager
        self.reviewManager = reviewManager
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
    
    func setFilteredPhotos(_ photos: [PhotoItem]) {
        photoItems = photos.filter { $0.decision == .undecided }
        currentCardIndex = 0
    }
    
    func loadPhotos() async {
        isLoading = true
        defer { isLoading = false }
        
        await photoService.fetchPhotos(from: selectedAlbum)

        totalPhotosInAlbum = photoService.assets.count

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
        prefetchUpcomingImages()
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
    
    func undo() {
        guard canUndo else { return }
        
        // DecisionManager에서 마지막 결정 취소
        guard let undoInfo = decisionManager.undoLastDecision() else { return }
        
        // 실제 라이브러리 변경 되돌리기
        Task {
            // 해당 asset 찾기
            guard let asset = photoService.fetchAsset(by: undoInfo.assetID) else { return }
            
            do {
                // 즐겨찾기였다면 해제
                if undoInfo.previousMetadata.isFavorite {
                    try await photoService.unmarkAsFavorite(asset: asset)
                }
                
                // 앨범 이동이었다면 해당 앨범에서 제거
                if let albumID = undoInfo.previousMetadata.movedToAlbumID,
                   let album = albums.first(where: { $0.id == albumID })
                {
                    try await photoService.removeAssetFromAlbum(asset: asset, album: album)
                }
            } catch {
                print("Undo 실패: \(error)")
            }
        }
        
        // 이전 카드로 돌아가기
        currentCardIndex -= 1
        decisionManager.moveToPrevious()
    }
    
    func handleFavorite() {
        guard currentCardIndex < photoItems.count else { return }
        
        let photoItem = photoItems[currentCardIndex]
        
        // 실제 사진 라이브러리에 즐겨찾기 마킹
        Task {
            do {
                try await photoService.markAsFavorite(asset: photoItem.asset)
                decisionManager.recordDecision(for: photoItem.id, decision: .kept, isFavorite: true)
                moveToNextCard()
            } catch {
                print("즐겨찾기 실패: \(error)")
            }
        }
    }
    
    func handleMoveToAlbum(_ album: PhotoAlbum) {
        guard currentCardIndex < photoItems.count else { return }
        
        let photoItem = photoItems[currentCardIndex]
        
        // 실제 사진 라이브러리에서 앨범에 추가
        Task {
            do {
                try await photoService.addAssetToAlbum(asset: photoItem.asset, album: album)
                decisionManager.recordDecision(
                    for: photoItem.id,
                    decision: .kept,
                    movedToAlbumID: album.id
                )
                moveToNextCard()
                showMoveToAlbumSheet = false
            } catch {
                print("앨범 이동 실패: \(error)")
                showMoveToAlbumSheet = false
            }
        }
    }
    
    /// 썸네일 탭시 현재 카드와 순서 바꾸기
    func swapWithUpcomingPhoto(photoID: String) {
        guard currentCardIndex < photoItems.count else { return }
        
        // 선택한 사진의 실제 인덱스
        guard let targetIndex = photoItems.firstIndex(where: { $0.id == photoID }) else { return }
        
        // 현재 카드와 교환
        photoItems.swapAt(currentCardIndex, targetIndex)
    }
    
    func createAlbumAndMove(albumTitle: String) {
        guard currentCardIndex < photoItems.count else { return }
        
        let photoItem = photoItems[currentCardIndex]
        
        Task {
            do {
                // 새 앨범 생성
                let newAlbum = try await photoService.createAlbum(title: albumTitle)
                
                // 생성된 앨범에 사진 추가
                try await photoService.addAssetToAlbum(asset: photoItem.asset, album: newAlbum)
                
                // 결정 기록
                decisionManager.recordDecision(
                    for: photoItem.id,
                    decision: .kept,
                    movedToAlbumID: newAlbum.id
                )
                
                // 앨범 목록 새로고침
                await loadAlbums()
                
                moveToNextCard()
                showMoveToAlbumSheet = false
            } catch {
                print("앨범 생성 및 이동 실패: \(error)")
            }
        }
    }
    
    func deleteAlbum(_ album: PhotoAlbum) {
        Task {
            do {
                try await photoService.deleteAlbum(album)
                
                // 앨범 목록 새로고침
                await loadAlbums()
            } catch {
                print("앨범 삭제 실패: \(error)")
            }
        }
    }
    
    // MARK: - Private Methods

    private func moveToNextCard() {
        let oldIndex = currentCardIndex
        currentCardIndex += 1
        decisionManager.moveToNext()
        reviewManager.recordSwipe()  // Design Ref: §3 — 스와이프마다 카운트, 조건 충족 시 shouldRequestReview = true
        prefetchUpcomingImages()
        stopCachingPassedImage(at: oldIndex - 2)
    }

    private func prefetchUpcomingImages() {
        let prefetchStart = currentCardIndex + 3
        let prefetchEnd = min(prefetchStart + 5, photoItems.count)
        guard prefetchStart < photoItems.count else { return }

        let assets = Array(photoItems[prefetchStart ..< prefetchEnd]).map { $0.asset }
        photoService.prefetchImages(for: assets, targetSize: Self.prefetchTargetSize)
    }

    private func stopCachingPassedImage(at index: Int) {
        guard index >= 0, index < photoItems.count else { return }
        photoService.stopPrefetchingImages(for: [photoItems[index].asset],
                                           targetSize: Self.prefetchTargetSize)
    }

    private static let prefetchTargetSize = CGSize(width: 1170, height: 1800)
}
