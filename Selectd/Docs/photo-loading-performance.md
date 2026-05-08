# 사진 로딩 성능 개선 — 카드 전환 대기시간 1~3초에서 0.2~0.5초로 단축

**Selectd iOS · 1인 개발 · SwiftUI · PhotoKit**

---

## 한 줄 요약

카드를 넘길 때마다 발생하던 1~3초 이미지 로딩 지연을 **Sliding Window Prefetch + 이미지 로드 API 재설계**로 해결했다. 스피너가 거의 사라지고, 저화질 즉시 표시 후 고화질로 자연스럽게 전환되는 UX를 구현했다.

---

## 문제

Selectd는 사진을 카드 형태로 한 장씩 보여주고 스와이프로 보관/삭제를 결정하는 앱이다. 빠르게 스와이프할수록 매번 로딩 스피너가 나타났다. 카드를 넘기는 **그 시점부터** 다음 이미지 요청이 시작되기 때문이다.

```
[카드 스와이프] → [이미지 요청 시작] → [로딩 대기 1~3초] → [이미지 표시]
                                              ↑
                                         여기서 지연 발생
```

---

## 원인 분석

단일 원인이 아니라 세 가지가 복합적으로 작용하고 있었다.

**① 카드를 넘기는 순간에야 다음 이미지 요청이 시작됨**
카드가 화면에 뜨는 순간에야 이미지를 요청했다. 스와이프할 때마다 항상 로딩을 기다려야 했다.

**② 고화질 완료 전까지 화면에 아무것도 표시되지 않음**
`deliveryMode = .highQualityFormat`이 기본값이었다. 고화질 디코딩이 끝나기 전까지 콜백이 오지 않아 그동안 빈 화면이었다.

**③ 작은 썸네일에도 고화질 API를 호출해 자원 낭비**
70×70pt 썸네일 4개에 고화질 API를 4번씩 호출했다. 불필요한 I/O가 메인 카드 로딩 자원을 경쟁적으로 소모했다.

---

## 해결

### 1. Sliding Window Prefetch

`PHCachingImageManager`의 `startCachingImages`를 활용해 **화면에 보이는 3장 이후부터 5장을 미리 캐시**한다. 카드를 넘길 때마다 윈도우가 앞으로 이동하고, 지나간 카드 캐시는 즉시 해제한다.

```swift
private func moveToNextCard() {
    let oldIndex = currentCardIndex
    currentCardIndex += 1
    prefetchUpcomingImages()                   // 윈도우 전진
    stopCachingPassedImage(at: oldIndex - 2)   // 지나간 카드 캐시 해제
}

private func prefetchUpcomingImages() {
    let prefetchStart = currentCardIndex + 3   // 보이는 3장 이후부터
    let prefetchEnd = min(prefetchStart + 5, photoItems.count)
    guard prefetchStart < photoItems.count else { return }

    let assets = Array(photoItems[prefetchStart..<prefetchEnd]).map { $0.asset }
    photoService.prefetchImages(for: assets, targetSize: Self.prefetchTargetSize)
}
```

`+3`에서 시작하는 이유: 이 앱은 카드 3장을 겹쳐 렌더링한다. 즉 현재 카드 기준으로 앞 3장은 이미 로드 중이므로, 중복 요청 없이 그 다음부터 prefetch한다.

**Prefetch 크기 설계:** 처음에 iPhone 최대 해상도(1290×2796)를 사용했다. 두 가지 문제가 있었다.

1. **메모리**: 5~8장 × 장당 ~14MB = 최대 110MB+로 과도함
2. **캐시 미스**: `PHCachingImageManager`는 요청 크기가 캐시 크기보다 크면 캐시를 활용하지 않는다. 실제 카드 요청 크기(1170×~1800px)에 맞춰야 캐시 히트율이 보장된다.

결과적으로 `CGSize(width: 1170, height: 1800)`으로 조정해 두 문제를 모두 해결했다.

**Prefetch 시 `isNetworkAccessAllowed = false`:** 아직 결정하지 않은 사진을 미리 iCloud에서 다운로드하면 사용자가 의도하지 않은 데이터를 소비한다. 로컬 캐시에 있는 것만 prefetch하고, 실제 카드가 화면에 표시될 때 네트워크 접근을 허용했다.

---

### 2. 이미지 로드 API 재설계 — 점진적 로딩과 요청 생명주기 관리

`deliveryMode = .highQualityFormat`은 고화질 디코딩이 끝나기 전까지 이미지를 전달하지 않아 빈 화면이 유지됐다. `.opportunistic`으로 변경하면 저화질을 즉시 전달하고 이후 고화질로 교체된다.

이때 카드가 화면에서 사라질 때 아직 진행 중인 고화질 요청을 취소해야 한다. 그러려면 최종 로드 완료 여부를 호출부에서 알 수 있어야 했고, `isDegraded`와 `PHImageRequestID`를 반환하도록 API를 재설계했다.

```swift
// Before
func loadFullSizeImage(for asset: PHAsset, targetSize: CGSize,
                       completion: @escaping (UIImage?) -> Void) {
    let options = PHImageRequestOptions()
    options.deliveryMode = .highQualityFormat
    imageManager.requestImage(...) { image, _ in completion(image) }
}

// After
func loadCardImage(for asset: PHAsset, targetSize: CGSize,
                   completion: @escaping (UIImage?, Bool) -> Void) -> PHImageRequestID {
    let options = PHImageRequestOptions()
    options.deliveryMode = .opportunistic
    return imageManager.requestImage(...) { image, info in
        let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
        Task { @MainActor in completion(image, isDegraded) }
    }
}
```

```swift
// PhotoCardView.swift — 카드가 사라질 때 미완료 요청 취소
.onDisappear {
    if let id = imageRequestID, !isImageLoaded {
        photoService.cancelImageRequest(id)
    }
}
```

---

### 3. 썸네일 API 교체

`loadFullSizeImage`는 카드 이미지 외에 하단 70×70pt 썸네일 4개에도 쓰이고 있었다. 썸네일은 `loadCardImage`로 대체할 수 없는 별도 호출이라 이 쪽도 따로 교체했다. 실제 표시 크기에 맞는 `loadThumbnail`로 바꾸면서 불필요한 고화질 요청 4건이 제거되어 메인 카드 로딩과의 자원 경쟁이 해소됐다.

---

## 결과

| 항목 | 이전 | 이후 |
|------|------|------|
| 카드 전환 대기 | 1~3초 스피너 | 스피너 거의 제거 |
| 이미지 표시 | 고화질 완료까지 빈 화면 | 저화질 즉시 → 0.2~0.5초 내 고화질 전환 |
| 불필요한 요청 | 넘긴 카드도 계속 로드 | onDisappear 시 즉시 취소 |
| 메모리 | 캐시 해제 없음 | 슬라이딩 윈도우로 통제 |
