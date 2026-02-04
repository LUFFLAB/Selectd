//
//  DecisionManager.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Foundation
import Photos

/// 사진에 대한 결정 상태를 관리
@Observable
@MainActor
final class DecisionManager {
    private(set) var decisions: [String: PhotoDecision] = [:]
    private(set) var currentIndex: Int = 0
    
    private let storageKey = "photo_decisions"
    
    init() {
        loadDecisions()
    }
    
    // MARK: - Decision Management
    
    /// 사진에 대한 결정 기록
    func recordDecision(for assetID: String, decision: PhotoDecision) {
        decisions[assetID] = decision
        saveDecisions()
    }
    
    /// 특정 사진의 결정 상태 가져오기
    func getDecision(for assetID: String) -> PhotoDecision {
        decisions[assetID] ?? .pending
    }
    
    /// 임시 삭제된 사진 ID 목록
    func getTrashedAssetIDs() -> [String] {
        decisions
            .filter { $0.value == .trashed }
            .map { $0.key }
    }
    
    /// 보류 상태 사진 ID 목록
    func getPendingAssetIDs() -> [String] {
        decisions
            .filter { $0.value == .pending }
            .map { $0.key }
    }
    
    /// 결정 취소 (복구)
    func undoDecision(for assetID: String) {
        decisions[assetID] = .pending
        saveDecisions()
    }
    
    /// 여러 사진 일괄 삭제 (영구 삭제 전 상태 변경)
    func batchTrash(assetIDs: [String]) {
        for id in assetIDs {
            decisions[id] = .trashed
        }
        saveDecisions()
    }
    
    /// 여러 사진 복구하기
    func batchRestore(assetIDs: [String]) {
        for id in assetIDs {
            decisions[id] = .pending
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
        currentIndex = 0
        saveDecisions()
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
}
