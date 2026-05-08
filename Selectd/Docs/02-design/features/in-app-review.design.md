# Design: In-App Review (인앱 평가 요청)

> Plan → **Design** → Do → Check → Act

---

## Context Anchor

| 항목 | 내용 |
|------|------|
| WHY | App Store 평점 확보가 필요. 사용자가 충분히 앱을 경험한 시점에 요청해야 전환율이 높음 |
| WHO | 한 세션에서 10장 이상 스와이프하는 중간~헤비 유저 |
| RISK | Apple 시스템 제한(연 3회) + 앱 레벨 쿨타임(30일) 이중 관리 필요 |
| SUCCESS | 10장 스와이프 후 requestReview() 호출. 30일 내 재호출 없음 |
| SCOPE | ReviewRequestManager 신규 서비스 + SelectdApp/HomeViewModel/HomeView 소규모 수정 |

---

## 1. Overview

### 선택된 아키텍처: Option C — 독립 Service

기존 `PermissionManager`, `DecisionManager` 등과 동일한 패턴으로 `ReviewRequestManager`를 신규 서비스로 생성. `SelectdApp`에서 환경 주입, `HomeViewModel`이 의존성으로 주입받아 스와이프 시 호출.

### 핵심 제약

- `requestReview()`는 **SwiftUI `@Environment` 값**이므로 반드시 View에서 호출해야 함
- ViewModel은 "언제 요청할지"를 결정하고 View에 Observable 신호를 보내는 패턴

---

## 2. 아키텍처 다이어그램

```
SelectdApp
├── @State reviewManager = ReviewRequestManager()
└── .environment(reviewManager)
        │
        ▼
    HomeView
    ├── @Environment(ReviewRequestManager.self) reviewManager
    ├── @Environment(\.requestReview) requestReview  ← StoreKit
    ├── .onChange(of: reviewManager.shouldRequestReview) {
    │       requestReview()                           ← Apple 시스템 호출
    │       reviewManager.didRequestReview()          ← 상태 초기화
    │   }
    └── viewModel = HomeViewModel(
            photoService:    photoService,
            decisionManager: decisionManager,
            reviewManager:   reviewManager           ← 주입
        )
            │
            ▼
        HomeViewModel
        └── moveToNextCard() {
                reviewManager.recordSwipe()          ← 스와이프마다 호출
            }
```

---

## 3. ReviewRequestManager 상세 설계

### 3.1 클래스 구조

```swift
// Selectd/Core/Services/ReviewRequestManager.swift

import Foundation

@Observable
@MainActor
final class ReviewRequestManager {

    // MARK: - Constants
    static let swipeThreshold = 10       // 트리거 임계값
    static let cooldownDays = 30         // 앱 레벨 쿨타임 (일)
    private let lastRequestDateKey = "review_last_request_date"

    // MARK: - Observable State (View가 관찰)
    private(set) var shouldRequestReview = false

    // MARK: - Private State (인메모리, 세션 단위)
    private var sessionSwipeCount = 0
    private var hasRequestedThisSession = false

    // MARK: - Public Interface

    /// 스와이프마다 호출. 조건 충족 시 shouldRequestReview = true
    func recordSwipe() {
        sessionSwipeCount += 1
        guard sessionSwipeCount >= Self.swipeThreshold else { return }
        guard !isOnCooldown else { return }
        guard !hasRequestedThisSession else { return }
        shouldRequestReview = true
    }

    /// View에서 requestReview() 호출 직후 실행
    func didRequestReview() {
        shouldRequestReview = false
        hasRequestedThisSession = true        // 이번 세션 재호출 방지
        UserDefaults.standard.set(Date(), forKey: lastRequestDateKey)
    }

    // MARK: - Private

    private var isOnCooldown: Bool {
        guard let lastDate = UserDefaults.standard.object(forKey: lastRequestDateKey) as? Date else {
            return false  // 최초 요청: 쿨타임 없음
        }
        let days = Calendar.current.dateComponents([.day], from: lastDate, to: .now).day ?? 0
        return days < Self.cooldownDays
    }
}
```

### 3.2 상태 흐름

```
[앱 시작]
  sessionSwipeCount = 0
  hasRequestedThisSession = false
  shouldRequestReview = false

[스와이프 1~9장]
  sessionSwipeCount++ → guard 실패 → 아무것도 안 함

[스와이프 10장]
  sessionSwipeCount = 10 ≥ threshold ✓
  isOnCooldown? → UserDefaults 확인
    - 최초 or 30일 경과: false → 통과
    - 30일 이내: true → guard 실패, 종료
  hasRequestedThisSession? → false → 통과
  shouldRequestReview = true  ← View에 신호

[HomeView .onChange 실행]
  requestReview()          ← Apple 시스템 호출 (시트 표시 여부는 Apple이 결정)
  reviewManager.didRequestReview()
    shouldRequestReview = false
    hasRequestedThisSession = true
    UserDefaults: lastRequestDate = now

[스와이프 11~N장 (같은 세션)]
  hasRequestedThisSession = true → guard 실패 → 재호출 없음

[앱 재시작]
  sessionSwipeCount = 0 (인메모리 리셋)
  hasRequestedThisSession = false (인메모리 리셋)
  isOnCooldown: UserDefaults 확인 → 30일 이내면 여전히 쿨타임
```

---

## 4. 변경 파일 상세

### 4.1 신규: ReviewRequestManager.swift

- 경로: `Selectd/Core/Services/ReviewRequestManager.swift`
- 내용: 위 §3.1 전체

### 4.2 수정: SelectdApp.swift

```swift
// 추가 (기존 코드 유지, 1줄 추가)
@State private var reviewManager = ReviewRequestManager()

// body의 environment 체인에 추가
.environment(reviewManager)
```

**변경 위치**: `@State` 선언 블록 끝에 1줄, `.environment()` 체인에 1줄 (총 2줄 추가)

### 4.3 수정: HomeViewModel.swift

```swift
// init 파라미터 추가
init(
    photoService: any PhotoLibraryServiceProtocol,
    decisionManager: DecisionManager,
    reviewManager: ReviewRequestManager          // 신규
) {
    self.photoService = photoService
    self.decisionManager = decisionManager
    self.reviewManager = reviewManager           // 신규
}

// private 프로퍼티 추가
private let reviewManager: ReviewRequestManager

// moveToNextCard() 수정 (1줄 추가)
private func moveToNextCard() {
    let oldIndex = currentCardIndex
    currentCardIndex += 1
    decisionManager.moveToNext()
    reviewManager.recordSwipe()                  // 신규 추가
    prefetchUpcomingImages()
    stopCachingPassedImage(at: oldIndex - 2)
}
```

**변경 위치**: 프로퍼티 1줄, init 파라미터 + 대입 2줄, `moveToNextCard()` 1줄 (총 4줄)

### 4.4 수정: HomeView.swift

```swift
// import 추가
import StoreKit

// Environment 추가
@Environment(ReviewRequestManager.self) private var reviewManager
@Environment(\.requestReview) private var requestReview

// .task { } 블록 수정 — viewModel 초기화 시 reviewManager 전달
viewModel = HomeViewModel(
    photoService: photoService,
    decisionManager: decisionManager,
    reviewManager: reviewManager                  // 신규
)

// .onChange modifier 추가 (NavigationStack에 체인)
.onChange(of: reviewManager.shouldRequestReview) { _, should in
    guard should else { return }
    requestReview()
    reviewManager.didRequestReview()
}
```

**변경 위치**: import 1줄, @Environment 2줄, init 파라미터 1줄, .onChange 4줄 (총 8줄)

---

## 5. 변경 요약

| 파일 | 유형 | 변경 규모 |
|------|------|----------|
| `ReviewRequestManager.swift` | Create | ~50줄 |
| `SelectdApp.swift` | Modify | +2줄 |
| `HomeViewModel.swift` | Modify | +4줄 |
| `HomeView.swift` | Modify | +8줄 |
| **합계** | | **~64줄** |

---

## 6. 엣지 케이스 처리

| 케이스 | 처리 방식 |
|--------|----------|
| `requestReview()` 호출 후 시트가 안 뜸 (Apple 제한) | 수용 — `didRequestReview()`는 호출 즉시 실행 (시트 표시 여부 무관) |
| Undo로 카드를 되돌릴 때 | `undo()`는 `moveToNextCard()`를 호출하지 않으므로 카운트 증가 없음 ✓ |
| 즐겨찾기/앨범이동 액션 | `handleFavorite()`, `handleMoveToAlbum()` 내부에서 `moveToNextCard()` 호출 → 자동으로 카운트됨 ✓ |
| 앨범 변경 시 | `selectAlbum()` 내에서 `currentCardIndex = 0`만 리셋. sessionSwipeCount는 누적 유지 (의도적) |
| 시뮬레이터 | Apple이 시트 표시 안 할 수 있음 — 실기기 테스트 필요 |

---

## 7. 테스트 시나리오

| # | 시나리오 | 기대 결과 |
|---|----------|----------|
| T1 | 앱 설치 후 처음으로 10장 스와이프 | `requestReview()` 호출됨 (UserDefaults 확인) |
| T2 | 요청 직후 추가 스와이프 | `hasRequestedThisSession = true`로 재호출 없음 |
| T3 | 요청 후 앱 재시작 → 10장 스와이프 | 30일 쿨타임 → 재호출 없음 |
| T4 | 30일 경과 후 10장 스와이프 | `requestReview()` 재호출됨 |
| T5 | 9장 스와이프 후 앱 재시작 → 1장 | 카운트 리셋 → 재호출 없음 (세션 단위) |
| T6 | Undo 반복 중 | `moveToNextCard()` 미호출 → 카운트 증가 없음 |
| T7 | 즐겨찾기로 10장 처리 | `handleFavorite()` → `moveToNextCard()` → 카운트됨 |

---

## 8. 미리보기 영향

`HomeView` Preview는 현재 `.environment(ReviewRequestManager.self)` 없이 작동하면 크래시.
Preview에 추가 필요:

```swift
#Preview {
    HomeView()
        .environment(PhotoLibraryService())
        .environment(DecisionManager())
        .environment(ReviewRequestManager())   // 추가
}
```

---

## 9. Implementation Guide

### 9.1 구현 순서

1. `ReviewRequestManager.swift` 생성 (독립적, 가장 먼저)
2. `SelectdApp.swift` 수정 (환경 주입)
3. `HomeViewModel.swift` 수정 (의존성 추가)
4. `HomeView.swift` 수정 (Environment + onChange)

### 9.2 주의사항

- `StoreKit` import는 `HomeView.swift`에만 필요 (`requestReview`가 View에서 사용)
- `ReviewRequestManager` 자체에는 StoreKit import 불필요 (순수 로직만)
- `didRequestReview()`는 `requestReview()` 호출 후 즉시 실행 (비동기 아님)

### 9.3 Session Guide

| Module | 파일 | 예상 소요 |
|--------|------|----------|
| M1 | ReviewRequestManager.swift (Create) | 10분 |
| M2 | SelectdApp.swift + HomeViewModel.swift (Modify) | 5분 |
| M3 | HomeView.swift (Modify + Preview 수정) | 5분 |

**권장 세션**: 단일 세션 (전체 ~20분)
`/pdca do in-app-review` 로 전체 구현 진행 가능
