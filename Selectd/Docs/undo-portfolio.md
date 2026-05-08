# Undo — iOS 사진 라이브러리의 즉시 반영을 역연산으로 되돌리기

**Selectd iOS · 1인 개발 · SwiftUI · PhotoKit · MVVM**

---

## 한 줄 요약

iOS 사진 라이브러리에 **즉시 반영되는 액션도 완전히 되돌릴 수 있는 Undo 시스템**을 설계했다.
역연산에 필요한 메타데이터를 히스토리 스택에 함께 보존하는 방식으로, 앱 메모리 밖의 변경까지 취소한다.

---

## 배경

Selectd는 Tinder 스타일로 사진을 한 장씩 스와이프하며 정리하는 앱이다. 빠르게 넘기다 보면 실수가 생긴다. 즐겨찾기로 보낼 의도 없이 하트를 눌렀거나, 엉뚱한 앨범으로 이동시키는 경우다.

**"Undo 버튼을 만들자"** — 처음엔 단순해 보였다.

---

## 문제 — 어떤 액션은 앱 밖에 즉시 반영된다

막상 구현하려니 핵심 장애물이 보였다. 앱의 액션이 두 종류로 나뉜다는 것이다.

```mermaid
graph LR
    A([스와이프 액션]) --> B{어디에 반영?}
    B -->|좌/우 스와이프| C["앱 내부 상태\n(앱 종료 시 사라짐)"]
    B -->|하트 · 앨범 이동| D["iOS 사진 라이브러리\n(앱 종료 후에도 유지)"]

    style D fill:#ff6b6b,color:#fff
```

단순 스와이프는 앱 안에서만 기록하는 거라 되돌리기 쉽다. 변수 하나 바꾸면 된다.

문제는 즐겨찾기와 앨범 이동이다. 이건 `PHPhotoLibrary.performChanges`를 통해 iOS 사진 라이브러리에 **직접 쓰는 작업**이다. 앱을 종료해도, 다른 앱에서 사진을 열어봐도 변경이 그대로 남는다.

Undo가 동작하려면 두 가지가 동시에 이루어져야 했다.
1. 화면에서 카드가 돌아온다 (앱 상태 복원)
2. 라이브러리의 변경이 실제로 취소된다 (역연산 실행)

---

## 첫 시도 — 왜 단순 rollback으로 안 됐나

첫 구현은 간단했다. 각 사진에 내린 결정 상태를 `.undecided`로 되돌리고, 카드 인덱스를 하나 줄이면 되는 줄 알았다.

```swift
// 첫 번째 시도
func undo() {
    decisions[assetID] = .undecided  // 앱 상태만 복원
    currentCardIndex -= 1
}
```

화면에선 카드가 돌아왔다. 그런데 사진 앱을 열어보면 즐겨찾기는 그대로, 앨범에도 그대로였다.

원인은 데이터 구조에 있었다.

```mermaid
flowchart LR
    A["하트 버튼"] --> B["decisions[id] = .kept"]
    C["앨범 이동"] --> B
    D["좌 스와이프"] --> B

    B --> E["Undo 시도"]
    E --> F{어떤 역연산?}
    F --> G["❌ 알 수 없음\n.kept 만으로는\n즐겨찾기인지\n앨범이동인지\n구분 불가"]

    style G fill:#ff6b6b,color:#fff
```

앱은 **결과(`kept`)만 기록**했다. 이 사진이 어떻게 `kept`가 됐는지 — 단순 스와이프인지, 즐겨찾기인지, 어느 앨범으로 이동했는지 — 는 전혀 알 수 없었다. 역연산을 실행하려면 **어떤 작업이었는지**가 반드시 필요한데, 그 정보가 애초에 없었다.

---

## 해결 — 작업 내역을 함께 기록하기

### 데이터 구조 재설계

결정의 종류뿐 아니라 **어떤 작업이었는지**까지 담도록 구조를 바꿨다.

```swift
// Before
enum PhotoDecision { case kept, trashed, undecided }

// After
struct PhotoDecisionMetadata: Codable {
    var decision: PhotoDecision
    var isFavorite: Bool = false        // 즐겨찾기였는지
    var movedToAlbumID: String? = nil   // 어느 앨범으로 이동했는지
}
```

### 히스토리 스택 + 역연산 선택 실행

스와이프마다 변경 전 상태를 히스토리에 쌓고, Undo 시 메타데이터를 읽어 필요한 역연산만 골라 실행한다.

기존 Undo는 이랬다.

```swift
// Before — 앱 상태만 되돌림
func undo() {
    decisions[assetID] = .undecided
    currentCardIndex -= 1
    // → 화면은 돌아오지만, 라이브러리 변경은 그대로 남음
}
```

바뀐 Undo는 히스토리에서 꺼낸 메타데이터를 보고 역연산을 결정한다.

```mermaid
flowchart TD
    A([스와이프]) --> B["PhotoDecisionMetadata 기록\nisFavorite / movedToAlbumID 포함"]
    B --> C["히스토리 스택 push\n(변경 전 상태 보존)"]
    C --> D([다음 사진])

    D -.->|실수| E([Undo 버튼])
    E --> F["히스토리 스택 pop"]
    F --> G{메타데이터 확인}

    G -->|isFavorite == true| H["unmarkAsFavorite\n→ 라이브러리 복원"]
    G -->|movedToAlbumID != nil| I["removeAssetFromAlbum\n→ 라이브러리 복원"]
    G -->|둘 다 없음| J["앱 상태 복원만"]

    H & I & J --> K([카드 복원 완료 ✓])

    style E fill:#4dabf7,color:#fff
    style K fill:#51cf66,color:#fff
```

Undo 실행 코드는 메타데이터를 읽어 필요한 처리만 선택한다.

```swift
func undo() {
    guard let undoInfo = decisionManager.undoLastDecision() else { return }

    Task {
        guard let asset = photoService.fetchAsset(by: undoInfo.assetID) else { return }

        if undoInfo.previousMetadata.isFavorite {
            try await photoService.unmarkAsFavorite(asset: asset)
        }

        if let albumID = undoInfo.previousMetadata.movedToAlbumID,
           let album = albums.first(where: { $0.id == albumID }) {
            try await photoService.removeAssetFromAlbum(asset: asset, album: album)
        }
        // 단순 스와이프였다면 → 여기까지 아무것도 실행하지 않음
    }

    currentCardIndex -= 1
}
```

이제 즐겨찾기든, 앨범 이동이든, 단순 스와이프든 — 각 케이스에 맞는 역연산만 정확하게 실행된다.

---

## 추가로 설계한 경계 조건

| 케이스 | Undo 동작 | 이유 |
|--------|----------|------|
| 단순 스와이프 | 앱 상태만 복원 | 라이브러리 변경 없음 |
| 즐겨찾기 | 앱 상태 복원 + `unmarkAsFavorite` | 라이브러리에 반영된 변경 취소 |
| 앨범 이동 | 앱 상태 복원 + `removeAssetFromAlbum` | 라이브러리에 반영된 변경 취소 |
| 영구 삭제 | **Undo 불가** | `PHAssetChangeRequest.deleteAssets`는 역연산 자체가 없음. 되돌릴 수 없는 작업을 되돌릴 수 있는 척 하지 않는 게 더 정직하다 |

**히스토리 크기 제한**: 기본 30개, 프리미엄 50개. 무한정 쌓으면 메모리가 계속 증가하기 때문에 초과 시 가장 오래된 항목부터 제거했다.

---

## 배운 것

이 작업에서 배운 건 구현 방법이 아니라 **순서**였다.

기능을 어떻게 되돌릴지 고민하기 전에, **무엇을 기억해야 되돌릴 수 있는지**를 먼저 설계했어야 했다. 데이터 구조가 충분히 기억하지 못하면, 아무리 영리한 Undo 로직을 짜도 정보가 없어 실행할 수 없다.

기능의 복잡도가 올라갈수록, 그 복잡도를 **데이터 구조 설계로 먼저 흡수**해야 한다. 구현은 그 다음이다.
