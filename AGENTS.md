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
| 넘긴 사진은 남긴다. 손으로 밀거나 쓸거나 X를 확인하고 휴지통을 누른 사진만 버린다. 이전 사진을 보는 것만으로는 결정이 바뀌지 않는다. | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)의 `pass`, `dropMarked`, `dropping`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `previousKeepsDecision`, `passingNeverTrashes`, `dropOthers`, `firstTapOnlyMarks`, `previewedCrossIsNotADecision`, `unseenCuts` |
| 정한 사진은 다시 켜도 나오지 않는다. 치던 동그라미도 그대로 보인다. | [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `resume`, `resumeSheet`, `circlesSurviveRelaunch`, [DecisionTests](Selectd/PhotoCleanerTests/DecisionTests.swift)의 `relaunch` |
| 저장에 성공한 뒤에만 다음으로 넘어간다. 기록을 읽거나 줄이지 못해도 앞선 결정을 잃지 않는다. | [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)의 `ready`와 `commit`이 Bool을 돌려준다. [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `failedWrite`, [DecisionTests](Selectd/PhotoCleanerTests/DecisionTests.swift)의 `tornWrite`, `failedCompaction` |
| 왼쪽으로 밀면 버리고 오른쪽으로 밀면 남긴다. 위로 밀면 다음, 아래로 밀면 이전이다. | [SwipeMotion](Selectd/Selectd/Features/Feed/SwipeMotion.swift), [GestureTests](Selectd/PhotoCleanerTests/GestureTests.swift)의 `directions`, `flicks`, `diagonalSweep` |
| 밀 때 아래에서 올라오는 사진과 실제로 넘어가는 사진이 같다. | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)의 `destination(after:)` 하나를 미리보기와 이동이 함께 쓴다. [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `previewMatches` |
| 한 장면은 30컷까지 한 화면에 들어간다. | [SheetLayout](Selectd/Selectd/Features/Feed/SheetLayout.swift), [GestureTests](Selectd/PhotoCleanerTests/GestureTests.swift), [RollTests](Selectd/PhotoCleanerTests/RollTests.swift) |
| 원본은 휴지통에서 확인한 사진만 지운다. 하나라도 찾을 수 없으면 아무것도 지우지 않는다. | [TrashManager](Selectd/Selectd/Core/Services/TrashManager.swift), [LibraryTests](Selectd/PhotoCleanerTests/LibraryTests.swift)의 `refuseStaleDeletion` |
| 시작 버튼, 중복 설명, 나머지를 한꺼번에 지우는 문구를 되살리지 않는다. | [문구 검사](scripts/check_ui_copy.py)가 알려진 Swift 리터럴과 한국어 번역, 폐기한 키에 파일 위치와 수정 방법을 표시한다. 처음 보는 표현과 화면 구성은 직접 검토한다. |
| 앨범에 추가한 일을 취소해도 원래 들어 있던 사진은 앨범에 남는다. | [AlbumAdditionTests](Selectd/PhotoCleanerTests/AlbumAdditionTests.swift) |
| 권한이 없어 생략된 테스트를 구분한다. | [검사 명령](scripts/check.py)의 `require_full_run`이 xcresult의 통과·실패·생략 수를 확인한다. |

새 회귀를 확인했다면 이전 동작으로 실패하는 검사를 먼저 확인하고, 같은 상태를 따로 관리하는 경로가 있는지 살핀다. 실제로 검사하는 범위만 표에 적는다.
