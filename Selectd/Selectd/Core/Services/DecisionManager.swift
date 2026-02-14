//
//  DecisionManager.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Foundation
import Photos

/// 사진 결정에 대한 추가 메타데이터
struct PhotoDecisionMetadata: Codable {
    var decision: PhotoDecision
    var isFavorite: Bool = false
    var movedToAlbumID: String? = nil
}

/// Undo를 위한 히스토리 아이템
struct DecisionHistoryItem {
    let assetID: String
    let previousMetadata: PhotoDecisionMetadata
}

/// 사진에 대한 결정 상태를 관리
@Observable
@MainActor
final class DecisionManager {
    static let defaultMaxUndoCount = 10
    static let premiumMaxUndoCount = 50
    private static let maxUndoCountKey = "max_undo_count"

    private(set) var decisions: [String: PhotoDecision] = [:]
    private(set) var decisionMetadata: [String: PhotoDecisionMetadata] = [:]
    private(set) var currentIndex: Int = 0

    // Undo를 위한 히스토리 스택
    private(set) var decisionHistory: [DecisionHistoryItem] = []

    var maxUndoCount: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: Self.maxUndoCountKey)
            return stored > 0 ? stored : Self.defaultMaxUndoCount
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.maxUndoCountKey)
        }
    }

    private let storageKey = "photo_decisions"
    private let metadataStorageKey = "photo_decision_metadata"
    
    init() {
        loadDecisions()
        loadMetadata()
    }
    
    // MARK: - Decision Management
    
    /// 사진에 대한 결정 기록
    func recordDecision(for assetID: String, decision: PhotoDecision, isFavorite: Bool = false, movedToAlbumID: String? = nil) {
        // 이전 메타데이터 저장 (Undo용)
        let previousMetadata = decisionMetadata[assetID] ?? PhotoDecisionMetadata(decision: .undecided)
        
        // 히스토리에 추가 (maxUndoCount까지만 저장)
        let historyItem = DecisionHistoryItem(assetID: assetID, previousMetadata: previousMetadata)
        decisionHistory.append(historyItem)
        if decisionHistory.count > maxUndoCount {
            decisionHistory.removeFirst()
        }
        
        // 새로운 결정 저장
        decisions[assetID] = decision
        decisionMetadata[assetID] = PhotoDecisionMetadata(
            decision: decision,
            isFavorite: isFavorite,
            movedToAlbumID: movedToAlbumID
        )
        
        saveDecisions()
        saveMetadata()
    }
    
    /// 특정 사진의 결정 상태 가져오기
    func getDecision(for assetID: String) -> PhotoDecision {
        decisions[assetID] ?? .undecided
    }
    
    /// 임시 삭제된 사진 ID 목록
    func getTrashedAssetIDs() -> [String] {
        decisions
            .filter { $0.value == .trashed }
            .map { $0.key }
    }
    
    /// 보관된 사진 ID 목록
    func getKeptAssetIDs() -> [String] {
        decisions
            .filter { $0.value == .kept }
            .map { $0.key }
    }
    
    /// 아직 결정하지 않은 사진 ID 목록
    func getUndecidedAssetIDs() -> [String] {
        decisions
            .filter { $0.value == .undecided }
            .map { $0.key }
    }
    
    /// 결정 취소 (초기 상태로 복구)
    func undoDecision(for assetID: String) {
        decisions[assetID] = .undecided
        saveDecisions()
    }
    
    /// 여러 사진 일괄 삭제 (영구 삭제 전 상태 변경)
    func batchTrash(assetIDs: [String]) {
        for id in assetIDs {
            decisions[id] = .trashed
        }
        saveDecisions()
    }
    
    /// 여러 사진 복구 (초기 상태로)
    func batchRestore(assetIDs: [String]) {
        for id in assetIDs {
            decisions[id] = .undecided
        }
        saveDecisions()
    }
    
    /// 결정 완전 제거 (영구 삭제 후)
    func removeDecisions(for assetIDs: [String]) {
        for id in assetIDs {
            decisions.removeValue(forKey: id)
        }
        saveDecisions()
    }
    
    /// 모든 결정 초기화
    func resetAllDecisions() {
        decisions.removeAll()
        decisionHistory.removeAll()
        currentIndex = 0
        saveDecisions()
    }
    
    /// 마지막 결정 취소 (Undo)
    /// - Returns: (assetID, 되돌려진 메타데이터)
    func undoLastDecision() -> (assetID: String, previousMetadata: PhotoDecisionMetadata)? {
        guard let last = decisionHistory.popLast() else { return nil }
        
        // 현재 메타데이터 저장 (되돌릴 내용)
        let currentMetadata = decisionMetadata[last.assetID] ?? PhotoDecisionMetadata(decision: .kept)
        
        // 이전 상태로 복원
        decisions[last.assetID] = last.previousMetadata.decision
        decisionMetadata[last.assetID] = last.previousMetadata
        
        saveDecisions()
        saveMetadata()
        
        return (assetID: last.assetID, previousMetadata: currentMetadata)
    }
    
    /// Undo 가능 여부
    var canUndo: Bool {
        !decisionHistory.isEmpty
    }
    
    // MARK: - Index Management
    
    /// 다음 사진으로 이동
    func moveToNext() {
        currentIndex += 1
    }
    
    /// 이전 사진으로 이동
    func moveToPrevious() {
        if currentIndex > 0 {
            currentIndex -= 1
        }
    }
    
    // MARK: - Persistence
    
    private func saveDecisions() {
        if let encoded = try? JSONEncoder().encode(decisions) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
    
    private func loadDecisions() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: PhotoDecision].self, from: data)
        else {
            return
        }
        decisions = decoded
    }
    
    private func saveMetadata() {
        if let encoded = try? JSONEncoder().encode(decisionMetadata) {
            UserDefaults.standard.set(encoded, forKey: metadataStorageKey)
        }
    }
    
    private func loadMetadata() {
        guard let data = UserDefaults.standard.data(forKey: metadataStorageKey),
              let decoded = try? JSONDecoder().decode([String: PhotoDecisionMetadata].self, from: data)
        else {
            return
        }
        decisionMetadata = decoded
    }
    
    /// 즐겨찾기 여부 확인
    func isFavorite(for assetID: String) -> Bool {
        decisionMetadata[assetID]?.isFavorite ?? false
    }
    
    /// 이동된 앨범 ID 가져오기
    func movedAlbumID(for assetID: String) -> String? {
        decisionMetadata[assetID]?.movedToAlbumID
    }
}
