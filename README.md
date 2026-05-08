# Selectd

Selectd는 사진을 한 장씩 넘기며 빠르게 정리하는 iOS 앱입니다. 사용자는 Tinder 스타일의 카드 인터페이스에서 사진을 보관하거나 임시 삭제하고, 필요하면 즐겨찾기나 앨범 이동까지 바로 처리할 수 있습니다.

[App Store에서 보기](https://apps.apple.com/kr/app/photocleaner-%EC%82%AC%EC%A7%84-%EC%A0%95%EB%A6%AC/id6759592708)

<p>
  <img src="Selectd/Docs/assets/app-store/screenshot-1.jpg" alt="Selectd save swipe screenshot" width="180">
  <img src="Selectd/Docs/assets/app-store/screenshot-2.jpg" alt="Selectd trash swipe screenshot" width="180">
  <img src="Selectd/Docs/assets/app-store/screenshot-3.jpg" alt="Selectd library screenshot" width="180">
  <img src="Selectd/Docs/assets/app-store/screenshot-4.jpg" alt="Selectd trash screen screenshot" width="180">
</p>

이 저장소는 단순한 앱 구현물만이 아니라, AI agent와 함께 제품을 계획하고 설계하고 배포한 과정을 함께 남긴 프로젝트입니다.

## 핵심 기능

- 카드 스와이프 기반 사진 정리
- 보관, 임시 삭제, 즐겨찾기, 앨범 이동
- Undo 히스토리와 역연산 기반 복구
- 사진 로딩 성능 개선을 위한 sliding window prefetch
- 한 세션에서 10장 이상 스와이프한 사용자에게 인앱 평가 요청
- fastlane과 GitHub Actions 기반 App Store 배포 자동화

## 기술 스택

- Swift, SwiftUI
- Photos / PhotoKit
- StoreKit
- MapKit
- Swift Testing
- fastlane
- GitHub Actions

외부 SPM 의존성 없이 Apple 프레임워크 중심으로 구성했습니다.

## 아키텍처

Selectd는 SwiftUI와 MVVM 구조를 기반으로 합니다.

- ViewModel과 Service는 `@Observable`과 `@MainActor`를 사용합니다.
- 앱 루트에서 핵심 서비스를 생성하고 SwiftUI Environment로 주입합니다.
- ViewModel은 View에서 필요한 상태와 액션을 조합하되, Photos framework 접근은 Service에 위임합니다.
- 사진 결정 상태는 `DecisionManager`가 관리하고 `UserDefaults`에 저장합니다.

주요 서비스:

- `PermissionManager`: 사진 라이브러리 권한 상태 관리
- `PhotoLibraryService`: 사진 fetch, 이미지 로딩, 앨범 CRUD, 즐겨찾기 처리
- `DecisionManager`: 보관/삭제 결정, 메타데이터, Undo 히스토리 관리
- `TrashManager`: 영구 삭제 처리
- `ReviewRequestManager`: 인앱 평가 요청 조건과 쿨타임 관리

## AI-native 개발 기록

이 프로젝트는 Claude Code를 개발 파트너로 사용했습니다. 기능을 바로 코드로 밀어 넣기보다, agent가 이해할 수 있는 문서와 실행 흔적을 남기면서 진행했습니다.

주로 사용한 흐름:

- `bkit-plan`: 기능의 Why, 요구사항, 성공 기준, 리스크, 변경 범위를 먼저 정리
- `design do`: 구현 전에 아키텍처, 상태 흐름, 파일 단위 변경 계획을 작성한 뒤 실제 코드 반영
- `/selectd-release-notes`: App Store 배포용 릴리즈 노트와 다국어 변경 문구를 fastlane metadata 구조에 맞춰 정리

대표 산출물:

- `Selectd/CLAUDE.md`: Claude Code가 프로젝트 구조와 규칙을 이해하기 위한 엔트리 문서
- `Selectd/AGENTS.md`: 다른 agent가 이어서 작업할 때 필요한 저장소 가이드
- `Selectd/Docs/01-plan/features/in-app-review.plan.md`: 인앱 평가 기능 계획 문서
- `Selectd/Docs/02-design/features/in-app-review.design.md`: 인앱 평가 기능 설계 문서
- `Selectd/Docs/photo-loading-performance.md`: 사진 로딩 병목과 prefetch 개선 기록
- `Selectd/Docs/undo-portfolio.md`: Undo 시스템 설계 회고와 포트폴리오 정리
- `Selectd/fastlane/metadata/*/release_notes.txt`: App Store Connect에 전달되는 언어별 릴리즈 노트

### `/selectd-release-notes` 자동화

`/selectd-release-notes`는 기능 구현 이후 릴리즈 커뮤니케이션을 정리하기 위해 사용한 프로젝트 전용 자동화입니다. 단순히 "무엇을 만들었다"를 적는 것이 아니라, 실제 배포 단위에서 사용자에게 보일 문장으로 바꾸고 fastlane이 읽는 metadata 파일에 반영하는 흐름으로 사용했습니다.

이번 릴리즈에서는 인앱 평가 기능을 사용자 관점의 짧은 문장으로 정리하고, 다음 언어별 `release_notes.txt`에 반영했습니다.

- `en-AU`, `en-CA`, `en-GB`, `en-US`
- `ja`
- `ko`
- `zh-Hans`, `zh-Hant`

이 방식의 장점은 코드 변경, App Store 문구, fastlane 배포 입력값이 따로 놀지 않는다는 점입니다. 기능 구현이 끝난 뒤 agent가 릴리즈 노트를 생성하고, 사람이 다시 fastlane metadata 구조에 맞춰 옮기는 단계를 줄였습니다. 결과적으로 App Store 심사 제출까지 이어지는 `deliver(skip_metadata: false)` 흐름에서 언어별 변경 문구가 함께 관리됩니다.

## TDD와 검증 방식

기능 구현은 테스트 가능한 단위부터 분리하는 방식으로 진행했습니다. 특히 `DecisionManager`처럼 앱 동작의 핵심 상태를 다루는 로직은 Swift Testing 기반 테스트를 두었습니다.

테스트된 주요 시나리오:

- 보관/삭제 결정 저장
- 알 수 없는 사진의 기본 상태 처리
- Undo 히스토리 동작
- Undo 최대 개수 제한
- 임시 삭제된 사진 ID 필터링
- 전체 결정 초기화
- `HomeViewModel`의 사진 로딩과 prefetch 호출 경계

PhotoKit처럼 시스템 권한과 실제 사진 라이브러리에 의존하는 영역은 mock service와 제한적인 integration test를 함께 사용했습니다.

## 구현에서 어필할 수 있는 지점

### Undo를 단순 상태 복구가 아니라 역연산으로 설계

스와이프는 앱 내부 상태만 바꾸지만, 즐겨찾기와 앨범 이동은 iOS 사진 라이브러리에 즉시 반영됩니다. Selectd는 단순히 카드를 되돌리는 데서 끝내지 않고, `PhotoDecisionMetadata`에 액션 메타데이터를 남겨 필요한 경우 `unmarkAsFavorite`, `removeAssetFromAlbum` 같은 역연산까지 실행합니다.

### 체감 성능을 UX 기준으로 개선

초기 구현에서는 다음 카드가 나타날 때 고화질 이미지를 요청해 1~3초의 스피너가 보였습니다. 이후 보이는 카드 3장 뒤의 사진 5장을 미리 캐싱하는 sliding window prefetch를 도입해 카드 전환 대기 시간을 줄였습니다.

### StoreKit 제약을 ViewModel과 View 경계로 분리

`requestReview()`는 SwiftUI Environment 값이므로 View에서 호출되어야 합니다. Selectd는 `ReviewRequestManager`가 요청 타이밍만 판단하고, `HomeView`가 실제 StoreKit 호출을 수행하도록 나눴습니다. 이 구조 덕분에 테스트 가능한 상태 로직과 프레임워크 호출 경계가 분리됩니다.

### 배포 흐름까지 문서화

GitHub Actions에서 `patch`, `minor`, `major` 버전 bump를 선택해 fastlane lane을 실행하는 흐름을 구성했습니다. fastlane 설정은 버전/빌드 번호 증가, signing match, archive, App Store Connect 업로드, 심사 제출까지 연결하도록 작성되어 있습니다.

## 프로젝트 구조

```text
Selectd/
  Selectd/
    App/
    Core/
      Models/
      Services/
    Features/
      Home/
      Onboarding/
      Permission/
      Settings/
      Trash/
    Resources/
  PhotoCleanerTests/
  Docs/
  fastlane/
```

## 실행

```sh
cd Selectd
open Selectd.xcodeproj
```

CLI 빌드:

```sh
cd Selectd
xcodebuild -project Selectd.xcodeproj -scheme PhotoCleaner -sdk iphonesimulator build
```

테스트:

```sh
cd Selectd
xcodebuild test -project Selectd.xcodeproj -scheme PhotoCleaner -destination 'platform=iOS Simulator,name=iPhone 16'
```

배포:

```sh
cd Selectd
bundle exec fastlane ios patch
bundle exec fastlane ios minor
bundle exec fastlane ios major
```

## 문서

- [Claude.md](Selectd/CLAUDE.md)
- [Agent.md](Selectd/AGENTS.md)
- [인앱 평가 계획](Selectd/Docs/01-plan/features/in-app-review.plan.md)
- [인앱 평가 설계](Selectd/Docs/02-design/features/in-app-review.design.md)
- [사진 로딩 성능 개선](Selectd/Docs/photo-loading-performance.md)
- [Undo 포트폴리오 노트](Selectd/Docs/undo-portfolio.md)

## 라이선스

이 프로젝트는 [LICENSE](LICENSE)를 따릅니다.
