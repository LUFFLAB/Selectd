# Selectd 작업 기준

먼저 [인수인계](HANDOFF.md)와 `git status -sb`를 확인한다. 이 저장소는 앱 하나와 Swift Testing 테스트 타깃을 담고 있다. [README](README.md)는 프로젝트 입구다. 이전 스토어 이미지와 과거 설계 문서는 당시 구현 자료다.

## 작업과 검증

- 저장소 루트에서 `open Selectd/Selectd.xcodeproj`를 실행한다. 공유 스킴은 **PhotoCleaner**, 앱 표시는 **Selectd**, 테스트 타깃은 **PhotoCleanerTests**다.
- 로컬과 [CI](.github/workflows/check.yml)에서 `python3 scripts/check.py`를 사용한다. Python 3, Xcode, iPhone 16을 지원하는 iOS 시뮬레이터 런타임이 필요하다. 임시 기기에 사진을 추가하고 권한을 부여한다. 문구 검사만 실행하려면 `python3 scripts/check_ui_copy.py`를 사용한다.
- SwiftUI 화면과 모델을 `Selectd/Selectd/Features`의 해당 기능 옆에 둔다. 공통 모델과 PhotoKit 서비스는 `Core`, 사용자 문구는 `Resources`의 문자열 카탈로그에서 관리한다. 기존 Swift 들여쓰기 4칸과 `@Observable`, `@MainActor` 사용 방식을 따른다.
- UI를 바꾸면 테스트 보관함에서 [첫 사용 경로](HANDOFF.md#처음-5분)를 직접 확인한다. 화면 녹화와 테스트에서 확인하지 못한 범위를 함께 기록한다. 자동 검사는 처음 쓰는 사람이 동작을 발견하는지 판정할 수 없다.
- 앱과 배포 변경을 구분한다. [배포 워크플로](.github/workflows/deploy.yml)는 심사 제출과 자동 출시를 포함한다. 검증 명령은 배포 워크플로를 호출하지 않는다.

## 같은 문제가 다시 생기지 않게 하는 장치

| 지킬 동작 | 구현과 검사 |
|---|---|
| 사진과 영상에서 다음으로 탭할 때 남기고, 이전으로 탭할 때는 기존 결정을 유지한다. 표지 이동은 건너간 항목을 처리하지 않는다. | [StoryTap과 StoryProgress](Selectd/Selectd/Features/Organize/ReviewSession.swift), [SwipeSessionTests](Selectd/PhotoCleanerTests/SwipeSessionTests.swift)의 `keepsAllOnRelaunch`, `tappedFromLater`, `storyHistory`, `directJumps` |
| 왼쪽 스와이프는 삭제, 오른쪽은 남기기다. 아래로 당길 때는 실행 취소 기록을 쓴다. | [PhotoSwipe](Selectd/Selectd/Features/Home/PhotoSwipe.swift), [SwipeActionTests](Selectd/PhotoCleanerTests/SwipeActionTests.swift)의 `resolvesDominantDirection`, `vertical`, [SwipeSessionTests](Selectd/PhotoCleanerTests/SwipeSessionTests.swift)의 `changeTapDecision` |
| 오므리는 도중에는 화면에 보인 크기를, 쓸기 시작할 때는 보인 체크를 이어받는다. | [PhotoPinch.Direction.inward(startingAt:)](Selectd/Selectd/Features/Organize/PhotoPinch.swift)와 [PhotoRange](Selectd/Selectd/Features/Organize/PhotoRangeGesture.swift)의 필수 인자, `continuePinch`, [MomentSelectionTests](Selectd/PhotoCleanerTests/MomentSelectionTests.swift)의 `continueChecks`, `catchUp`, `isolatedChecks` |
| 사진을 곧바로 조작할 수 있게 유지한다. 시작 버튼, 중복 설명, 썸네일을 누른 뒤 나머지를 일괄 삭제하는 문구를 되살리지 않는다. | [문구 검사](scripts/check_ui_copy.py)가 알려진 Swift 리터럴과 한국어 번역, 폐기한 키에 파일 위치와 수정 방법을 표시한다. 처음 보는 표현과 화면 구성은 직접 검토한다. |
| 비교할 때 남길 사진을 직접 고르고, 앨범 작업 취소는 원래 속해 있던 사진을 보존한다. | [OrganizationTests](Selectd/PhotoCleanerTests/OrganizationTests.swift), [AlbumAdditionTests](Selectd/PhotoCleanerTests/AlbumAdditionTests.swift) |
| 권한이나 사진 수가 부족해 생략된 테스트를 구분한다. | [검사 명령](scripts/check.py)의 `require_full_run`이 xcresult의 통과·실패·생략 수를 확인한다. |

새 회귀를 확인했다면 이전 동작으로 실패하는 검사를 먼저 확인하고, 같은 상태를 따로 관리하는 경로가 있는지 살핀다. 실제로 검사하는 범위만 표에 적는다.
