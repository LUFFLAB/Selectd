# Selectd

하루 치 사진과 동영상을 스토리처럼 넘기며 정리하는 iOS 앱입니다. 탭하면 남기고 다음 사진으로 넘어가며, 왼쪽으로 밀면 앱 휴지통에 담깁니다. 연달아 찍은 사진은 한 화면에 모여 나옵니다. 남길 컷은 탭해서 노란 동그라미를 치고, 버릴 컷은 쓸어서 빨간 X를 칩니다.

[인수인계](HANDOFF.md) · [작업 기준과 회귀 검사](AGENTS.md) · [App Store](https://apps.apple.com/kr/app/photocleaner-%EC%82%AC%EC%A7%84-%EC%A0%95%EB%A6%AC/id6759592708)

## 실행과 확인

저장소 루트에서 프로젝트를 열고 **PhotoCleaner** 스킴을 선택합니다. 사진 접근을 허용하면 첫 화면에서 바로 정리할 수 있습니다.

```sh
open Selectd/Selectd.xcodeproj
python3 scripts/check.py
```

검사 명령은 문구를 확인하고 새 iPhone 시뮬레이터에서 사진 권한과 테스트용 사진을 준비한 뒤 Swift Testing을 실행합니다. [GitHub Actions](.github/workflows/check.yml)도 같은 명령을 사용합니다. 실행 환경과 수동 확인 항목은 [작업 기준](AGENTS.md)에 있습니다.

## 코드 찾기

| 경로 | 역할 |
|---|---|
| [App](Selectd/Selectd/App) | 권한에 따른 화면 전환, 사진·격자·달력 사이의 이동, 색연필 표시와 햅틱 |
| [Feed](Selectd/Selectd/Features/Feed) · [Clips](Selectd/Selectd/Features/Clips) | 사진과 장면 넘기기, 동그라미와 X, 필름, 영상 재생 |
| [Grid](Selectd/Selectd/Features/Grid) · [Calendar](Selectd/Selectd/Features/Calendar) · [Trash](Selectd/Selectd/Features/Trash) | 하루 격자에서 여러 장 고르기, 날짜 찾기, 복구와 원본 삭제 |
| [Core](Selectd/Selectd/Core) | PhotoKit 접근, 날짜와 장면 나누기, 결정 저장 |
| [테스트](Selectd/PhotoCleanerTests) | 권한과 실제 사진이 필요한 시나리오, 상태와 제스처 검사 |

SwiftUI, Photos, AVFoundation, StoreKit 등 Apple 프레임워크를 사용합니다. 앱의 화면 설정은 시스템, 라이트, 다크 중에서 고를 수 있습니다. 삭제 대상으로 표시한 항목은 앱 휴지통에서 복구할 수 있고 시스템 사진 보관함 삭제는 별도 확인을 거칩니다.

## 이전 구현과 배포 자료

기획, 에이전트와의 개발 과정, 다국어 릴리스 노트 자동화에 관한 초기 기록은 `git show ee2e9de:README.md`로 볼 수 있습니다.

- [이전 App Store 화면](Selectd/Docs/assets/app-store)에는 개편 전 카드 화면이 담겨 있습니다.
- [사진 로딩 개선 기록](Selectd/Docs/photo-loading-performance.md)과 [실행 취소 설계 회고](Selectd/Docs/undo-portfolio.md)는 초기 구현 과정을 다룹니다.
- [인앱 평가 계획](Selectd/Docs/01-plan/features/in-app-review.plan.md)과 [설계](Selectd/Docs/02-design/features/in-app-review.design.md)에 평가 요청 조건을 정리했습니다.
- [배포 워크플로](.github/workflows/deploy.yml)는 [Fastfile](Selectd/fastlane/Fastfile)을 통해 버전 변경, 서명, 업로드, 심사 제출과 자동 출시를 요청합니다. 배포 전 [버전과 스킴 차이](HANDOFF.md#배포-변경은-별도-보존)를 확인하세요.

[라이선스](LICENSE)
