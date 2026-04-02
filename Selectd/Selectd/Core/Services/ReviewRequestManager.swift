//
//  ReviewRequestManager.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//
import Foundation

/// 인앱 평가 요청 타이밍을 관리하는 서비스
/// - 세션 내 10장 스와이프 도달 시 shouldRequestReview = true 신호
/// - 앱 레벨 30일 쿨타임 (UserDefaults 저장)
/// - 세션 카운트는 인메모리 (앱 재시작 시 리셋)
@Observable
@MainActor
final class ReviewRequestManager {
    // MARK: - Constants

    static let swipeThreshold = 10
    static let cooldownDays = 30
    private let lastRequestDateKey = "review_last_request_date"

    private(set) var shouldRequestReview = false

    // MARK: - Private State (인메모리, 앱 재시작 시 리셋)

    private var sessionSwipeCount = 0 // Plan SC3: 세션 단위 카운트
    private var hasRequestedThisSession = false // 세션 내 중복 방지

    // MARK: - Public Interface

    /// 스와이프 발생마다 호출. 조건 충족 시 shouldRequestReview = true
    func recordSwipe() {
        sessionSwipeCount += 1

        // Plan SC1: 임계값 미달이면 종료
        guard sessionSwipeCount >= Self.swipeThreshold else { return }

        // Plan SC2: 쿨타임 중이면 종료
        guard !isOnCooldown else { return }

        // 세션 내 이미 요청했으면 종료
        guard !hasRequestedThisSession else { return }

        shouldRequestReview = true
    }

    /// HomeView에서 requestReview() 호출 직후 실행
    func didRequestReview() {
        shouldRequestReview = false
        hasRequestedThisSession = true // 이번 세션 재호출 방지
        UserDefaults.standard.set(Date(), forKey: lastRequestDateKey)
    }

    private var isOnCooldown: Bool {
        guard let lastDate = UserDefaults.standard.object(forKey: lastRequestDateKey) as? Date else {
            return false // 최초 요청: 쿨타임 없음
        }
        let days = Calendar.current.dateComponents([.day], from: lastDate, to: .now).day ?? 0
        return days < Self.cooldownDays
    }
}
