//
//  PhotoCleanerTests.swift
//  PhotoCleanerTests
//
//  Created by bishoe01 on 3/4/26.
//

@testable import PhotoCleaner
import Photos
import Testing

@Suite("DecisionManager", .serialized)
@MainActor
struct DecisionManagerTests {
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!

    @Test("결정 기록 - kept 저장")
    func recordDecision_savesKeptDecision() {
        let manager = DecisionManager(defaults: defaults)
        manager.recordDecision(for: "test-asset-id", decision: .kept)
        #expect(manager.getDecision(for: "test-asset-id") == .kept)
    }

    @Test("결정 기록 - trashed 저장")
    func recordDecision_savesTrashedDecision() {
        let manager = DecisionManager(defaults: defaults)
        manager.recordDecision(for: "test-asset-id", decision: .trashed)
        #expect(manager.getDecision(for: "test-asset-id") == .trashed)
    }

    @Test("존재하지 않는 ID는 undecided 반환")
    func getDecision_unknownID_returnsUndecided() {
        let manager = DecisionManager(defaults: defaults)
        #expect(manager.getDecision(for: "unknown-id") == .undecided)
    }

    @Test("undo - 마지막 결정 undecided로 복구")
    func undoLastDecision_restoresUndecided() {
        let manager = DecisionManager(defaults: defaults)
        manager.recordDecision(for: "id-1", decision: .trashed)
        _ = manager.undoLastDecision()
        #expect(manager.getDecision(for: "id-1") == .undecided)
    }

    @Test("undo - 히스토리 없을 때 nil 반환")
    func undoLastDecision_emptyHistory_returnsNil() {
        let manager = DecisionManager(defaults: defaults)
        let result = manager.undoLastDecision()
        #expect(result == nil)
    }

    @Test("canUndo - 결정 후 true")
    func canUndo_afterRecord_isTrue() {
        let manager = DecisionManager(defaults: defaults)
        manager.recordDecision(for: "id-1", decision: .kept)
        #expect(manager.canUndo == true)
    }

    @Test("canUndo - 초기 상태 false")
    func canUndo_initial_isFalse() {
        let manager = DecisionManager(defaults: defaults)
        #expect(manager.canUndo == false)
    }

    @Test("decisionHistory 최대 30개 유지")
    func decisionHistory_maxCount_respected() {
        let manager = DecisionManager(defaults: defaults)
        for i in 0 ..< 35 {
            manager.recordDecision(for: "asset-\(i)", decision: .kept)
        }
        #expect(manager.decisionHistory.count <= DecisionManager.defaultMaxUndoCount)
    }

    @Test("getTrashedAssetIDs - trashed 항목만 반환")
    func getTrashedAssetIDs_returnsOnlyTrashed() {
        let manager = DecisionManager(defaults: defaults)
        manager.recordDecision(for: "trash-1", decision: .trashed)
        manager.recordDecision(for: "keep-1", decision: .kept)
        let trashed = manager.getTrashedAssetIDs()
        #expect(trashed.contains("trash-1"))
        #expect(!trashed.contains("keep-1"))
    }

    @Test("resetAllDecisions - 모든 결정 초기화")
    func resetAllDecisions_clearsAll() {
        let manager = DecisionManager(defaults: defaults)
        manager.recordDecision(for: "id-1", decision: .kept)
        manager.recordDecision(for: "id-2", decision: .trashed)
        manager.resetAllDecisions()
        #expect(manager.decisions.isEmpty)
        #expect(manager.decisionHistory.isEmpty)
    }
}

// MARK: - HomeViewModel Prefetch Tests (Mock 사용)

@Suite("HomeViewModel - Prefetch")
@MainActor
struct HomeViewModelPrefetchTests {
    @Test("빈 라이브러리 - prefetch 호출 없음")
    func loadPhotos_emptyLibrary_noPrefetch() async {
        let mockService = MockPhotoLibraryService()
        mockService.stubbedPhotos = []

        let manager = DecisionManager()
        let vm = HomeViewModel(photoService: mockService, decisionManager: manager, reviewManager: ReviewRequestManager())
        await vm.loadPhotos()

        #expect(mockService.fetchPhotosCalled == true)
        #expect(mockService.prefetchCalledAssets.isEmpty)
    }

    @Test("fetchPhotos 호출 확인")
    func loadPhotos_callsFetchPhotos() async {
        let mockService = MockPhotoLibraryService()
        let manager = DecisionManager()
        let vm = HomeViewModel(photoService: mockService, decisionManager: manager, reviewManager: ReviewRequestManager())
        await vm.loadPhotos()
        #expect(mockService.fetchPhotosCalled == true)
    }

    @Test("로드 후 isLoading false")
    func loadPhotos_setsIsLoadingFalse() async {
        let mockService = MockPhotoLibraryService()
        let manager = DecisionManager()
        let vm = HomeViewModel(photoService: mockService, decisionManager: manager, reviewManager: ReviewRequestManager())
        await vm.loadPhotos()
        #expect(vm.isLoading == false)
    }
}

// MARK: - Integration Test (실제 Photos - 시뮬레이터)

@Suite("PhotoLibraryService - Integration")
@MainActor
struct PhotoLibraryServiceIntegrationTests {
    @Test("fetchPhotos - 권한 있을 때 PHAsset 배열 반환")
    func realPhotoFetch_whenAuthorized() async {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else {
            return
        }

        let service = PhotoLibraryService()
        await service.fetchPhotos(from: nil)
        #expect(service.assets.allSatisfy { $0.mediaType == .image || $0.mediaType == .video })
    }
}
