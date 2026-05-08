# Plan: In-App Review (인앱 평가 요청)

> StoreKit의 `requestReview`를 활용해 사용자가 한 세션에서 일정 장 이상 스와이프했을 때 인앱 별점 평가 시트를 띄우는 기능

---

## Executive Summary

| 항목 | 내용 |
|------|------|
| Feature | in-app-review |
| 작성일 | 2026-04-02 |
| 예상 기간 | 0.5일 (단순 구현) |

### Value Delivered (4-Perspective)

| 관점 | 내용 |
|------|------|
| Problem | 앱 평점이 없거나 적어 App Store 노출이 불리함 |
| Solution | 사용자가 앱을 실제로 쓸 때(10장 스와이프) 자연스럽게 평가 요청 |
| Function UX Effect | 방해 없이 적절한 타이밍에 시트가 올라와 평가 전환율 ↑ |
| Core Value | 앱 스토어 평점 확보 → 신규 유저 유입 품질 개선 |

---

## Context Anchor

| 항목 | 내용 |
|------|------|
| WHY | App Store 평점 확보가 필요. 사용자가 이미 충분히 앱을 경험한 시점에 요청해야 전환율이 높음 |
| WHO | 한 세션에서 10장 이상 스와이프하는 중간~헤비 유저 |
| RISK | Apple 시스템 레벨 제한(연 3회)과 앱 레벨 쿨타임(30일) 중복 관리 필요 |
| SUCCESS | 10장 스와이프 후 평가 시트가 표시됨. 30일 내 재요청 없음 |
| SCOPE | ReviewRequestManager 신규 서비스 + HomeViewModel 연동만 변경 |

---

## 1. 요구사항

### 기능 요구사항

| ID | 요구사항 | 우선순위 |
|----|----------|----------|
| FR-01 | 한 세션에서 누적 스와이프 10장 도달 시 `requestReview` 호출 | Must |
| FR-02 | 좌/우 스와이프 모두 카운트에 포함 | Must |
| FR-03 | 앱 레벨 쿨타임 30일 — 마지막 요청일로부터 30일 이내면 재요청 안 함 | Must |
| FR-04 | 세션 카운트는 인메모리(앱 재시작 시 리셋) | Must |
| FR-05 | 실제 시트 노출 여부는 Apple이 결정 (연 3회 시스템 제한) | 참고 |

### 비기능 요구사항

- **변경 최소화**: 기존 서비스(`DecisionManager`, `PhotoLibraryService` 등) 수정 없음
- **패턴 일관성**: `@Observable @MainActor final class` 패턴, `UserDefaults` 퍼시스턴스 유지
- **순수 Apple 프레임워크**: StoreKit 추가 (외부 SPM 의존성 없음)

---

## 2. 범위 (In/Out of Scope)

### In Scope
- `ReviewRequestManager` 신규 서비스 작성
- `SelectdApp`에서 환경 주입
- `HomeViewModel`에서 `reviewManager.recordSwipe()` 호출
- `HomeView`에서 `@Environment(\.requestReview)` 수신 후 매니저에 전달

### Out of Scope
- 커스텀 평가 UI (Apple 표준 시트만 사용)
- 평가 이후 분기 처리 (감사 메시지 등)
- Analytics 연동

---

## 3. 기술 설계 요약

### StoreKit requestReview 방식

iOS 16+에서 SwiftUI 방식:
```swift
// View에서
@Environment(\.requestReview) private var requestReview

// 호출
requestReview()
```

`requestReview`는 SwiftUI Environment 값이므로 **View 레이어에서 호출**해야 함.
ViewModel은 "요청해야 하는 타이밍"을 감지하고, View에 신호를 전달하는 패턴 사용.

### 아키텍처 흐름

```
HomeView (requestReview 환경값 보유)
    ↑ shouldRequestReview 관찰
HomeViewModel
    → reviewManager.recordSwipe() 호출
ReviewRequestManager
    - sessionSwipeCount: Int (인메모리)
    - lastRequestDate: Date? (UserDefaults)
    - shouldRequestReview: Bool (@Observable)
```

### ReviewRequestManager 핵심 로직

```swift
@Observable @MainActor final class ReviewRequestManager {
    static let swipeThreshold = 10
    static let cooldownDays = 30

    private(set) var shouldRequestReview = false  // View가 관찰
    private var sessionSwipeCount = 0

    func recordSwipe() {
        sessionSwipeCount += 1
        guard sessionSwipeCount >= Self.swipeThreshold else { return }
        guard !isOnCooldown else { return }
        shouldRequestReview = true
    }

    func didRequestReview() {
        shouldRequestReview = false
        sessionSwipeCount = 0  // 이번 세션 중복 방지
        saveLastRequestDate()
    }
}
```

### HomeView 연동

```swift
// HomeView.swift
@Environment(\.requestReview) private var requestReview

.onChange(of: viewModel.reviewManager.shouldRequestReview) { _, should in
    if should {
        requestReview()
        viewModel.reviewManager.didRequestReview()
    }
}
```

---

## 4. 성공 기준

| 기준 | 측정 방법 |
|------|----------|
| 10장 스와이프 후 `requestReview()` 호출됨 | 디버그 로그 또는 시뮬레이터 확인 |
| 30일 이내 재호출 없음 | UserDefaults 날짜 직접 확인 |
| 앱 재시작 후 카운트 리셋 | 5장 스와이프 → 재시작 → 5장 추가 → 미요청 확인 |
| 기존 스와이프 기능 정상 동작 | 회귀 없음 |

---

## 5. 구현 파일 목록

| 작업 | 파일 | 변경 유형 |
|------|------|----------|
| 신규 서비스 | `Selectd/Core/Services/ReviewRequestManager.swift` | Create |
| 환경 주입 | `Selectd/App/SelectdApp.swift` | Modify (소규모) |
| ViewModel 연동 | `Selectd/Features/Home/HomeViewModel.swift` | Modify (소규모) |
| View 연동 | `Selectd/Features/Home/HomeView.swift` | Modify (소규모) |

---

## 6. 리스크

| 리스크 | 대응 |
|--------|------|
| Apple이 연 3회 이상 호출 무시 | 앱 레벨 30일 쿨타임으로 과도한 호출 자체를 방지 |
| 시뮬레이터에서 시트 미표시 | 실기기 또는 `SKStoreReviewController` 디버그 빌드로 확인 |
| `requestReview`가 항상 시트를 보장하지 않음 | Apple 스펙 — 수용, 로그로 호출 여부만 추적 |
