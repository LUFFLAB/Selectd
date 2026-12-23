# Selectd

사진과 동영상을 전체 화면으로 넘기며 정리하는 iOS 앱입니다. 사진을 탭해 남기고, 왼쪽으로 밀어 앱 휴지통에 담습니다. 보고 있던 사진에서 두 손가락을 오므리면 같은 날의 사진을 여러 장 고를 수 있습니다.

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
| [App](Selectd/Selectd/App) | 권한에 따른 화면 전환, 정리·추천·보관함·휴지통 탭, 화면 스타일 |
| [Organize](Selectd/Selectd/Features/Organize) | 전체 화면 사진, 추천 묶음, 비슷한 사진 비교, 격자 선택 |
| [Home](Selectd/Selectd/Features/Home) · [Clips](Selectd/Selectd/Features/Clips) | 사진과 영상의 탭, 스와이프, 실행 취소, 앨범 추가와 재생 |
| [Core](Selectd/Selectd/Core) | PhotoKit 접근, 결정 저장, 촬영 시점별 분류, 유사 사진 탐색 |
| [테스트](Selectd/PhotoCleanerTests) | 권한과 실제 사진이 필요한 시나리오, 상태와 제스처 검사 |

SwiftUI, Photos, AVFoundation, MapKit, StoreKit 등 Apple 프레임워크를 사용합니다. 앱의 화면 설정은 시스템, 라이트, 다크 중에서 고를 수 있습니다. 삭제 대상으로 표시한 항목은 앱 휴지통에서 복구할 수 있고 시스템 사진 보관함 삭제는 별도 확인을 거칩니다.

## 이전 구현과 배포 자료

기획, 에이전트와의 개발 과정, 다국어 릴리스 노트 자동화에 관한 초기 기록은 `git show ee2e9de:README.md`로 볼 수 있습니다.

- [이전 App Store 화면](Selectd/Docs/assets/app-store)에는 개편 전 카드 화면이 담겨 있습니다.
- [사진 로딩 개선 기록](Selectd/Docs/photo-loading-performance.md)과 [실행 취소 설계 회고](Selectd/Docs/undo-portfolio.md)는 초기 구현 과정을 다룹니다.
- [인앱 평가 계획](Selectd/Docs/01-plan/features/in-app-review.plan.md)과 [설계](Selectd/Docs/02-design/features/in-app-review.design.md)에 평가 요청 조건을 정리했습니다.
- [배포 워크플로](.github/workflows/deploy.yml)는 [Fastfile](Selectd/fastlane/Fastfile)을 통해 버전 변경, 서명, 업로드, 심사 제출과 자동 출시를 요청합니다. 배포 전 [버전과 스킴 차이](HANDOFF.md#배포-변경은-별도-보존)를 확인하세요.

[라이선스](LICENSE)
