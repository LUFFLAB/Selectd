# Selectd 작업 기준

먼저 [인수인계](HANDOFF.md)와 `git status -sb`를 확인한다. 이 저장소는 앱 하나와 홈 화면 위젯, Swift Testing 테스트 타깃을 담고 있다. [README](README.md)는 프로젝트 입구다. 이전 스토어 이미지와 과거 설계 문서는 당시 구현 자료다.

## 작업과 검증

- 저장소 루트에서 `open Selectd/Selectd.xcodeproj`를 실행한다. 공유 스킴은 **PhotoCleaner**, 앱 표시는 **Selectd**, 테스트 타깃은 **PhotoCleanerTests**다.
- 로컬과 [CI](.github/workflows/check.yml)에서 `python3 scripts/check.py`를 사용한다. Python 3, Xcode, iPhone 16을 지원하는 iOS 시뮬레이터 런타임이 필요하다. 임시 기기에 사진을 추가하고 권한을 부여한다. 문구와 문서만 빠르게 보려면 `python3 scripts/check_ui_copy.py`와 `python3 scripts/check_docs.py`를 사용한다.
- SwiftUI 화면과 모델을 `Selectd/Selectd/Features`의 해당 기능 옆에 둔다. 공통 모델과 PhotoKit 서비스는 `Core`, 사용자 문구는 `Resources`의 문자열 카탈로그에서 관리한다. 기존 Swift 들여쓰기 4칸과 `@Observable`, `@MainActor` 사용 방식을 따른다.
- UI를 바꾸면 테스트 보관함에서 [첫 사용 경로](HANDOFF.md#처음-5분)를 직접 확인한다. 화면 녹화와 테스트에서 확인하지 못한 범위를 함께 기록한다. 자동 검사는 처음 쓰는 사람이 동작을 발견하는지 판정할 수 없다.
- 앱과 배포 변경을 구분한다. [배포 워크플로](.github/workflows/deploy.yml)는 심사 제출과 자동 출시를 포함한다. 검증 명령은 배포 워크플로를 호출하지 않는다.
- 시뮬레이터로 알 수 있는 것은 재 볼지 묻지 않는다. 만들어 눌러 본 뒤 결과 화면을 보인다. 실기기에서만 알 수 있는 것은 따로 적는다.

## 같은 문제가 다시 생기지 않게 하는 장치

| 지킬 동작 | 구현과 검사 |
|---|---|
| 넘긴 사진은 남긴다. 왼쪽으로 밀었거나 격자에서 직접 고른 사진만 버린다. 이전 사진을 보는 것만으로는 결정이 바뀌지 않는다. | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)의 `pass`, `trash`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `previousKeepsDecision`, `undoTrash`, `gridDecision` |
| 정리 화면은 언제나 한 장이다. 이어 찍은 사진은 사용자가 열 때만 펼치고, 이미 남긴 컷은 섞지 않는다. | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)의 `burst`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `burstsOneByOne`, `burstWithoutKept`, `burstSelection`, `burstKinds` |
| 정한 사진은 다시 켜도 나오지 않고 보던 사진부터 이어진다. 정리 탭은 날짜를 고르는 화면이고 하던 자리나 남은 사진이 있는 날을 아래 막대로 권한다. 홈에서 고른 묶음은 끝나면 홈으로 돌아가고 다른 묶음으로 튀지 않는다. | [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `resume`, `resumeBurst`, `upNext`, `paused`, `bundleEnds`, `bundlesStayApart`, `bundleVanishes`, [DecisionTests](Selectd/PhotoCleanerTests/DecisionTests.swift)의 `relaunch` |
| 정리하는 사이 사진이 늘거나 줄어 여행이 나뉘어도 보던 사진부터 이어진다. | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)의 `follow`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `tripSplits`, `tripSplitsWhileClosed`, `tripRemainderIsSmall`, `tripSplitsBehind` |
| 저장에 성공한 뒤에만 다음으로 넘어간다. 기록을 읽거나 줄이지 못해도 앞선 결정을 잃지 않는다. | [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)의 `commit`이 Bool을 돌려준다. [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `failedWrite`, [DecisionTests](Selectd/PhotoCleanerTests/DecisionTests.swift)의 `tornWrite`, `failedCompaction` |
| 위젯에서 정한 사진은 앱에 그대로 이어지고, 위젯이 없던 버전의 기록도 잃지 않는다. | 앱과 위젯은 App Group의 기록 하나를 함께 쓴다. [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)의 `widget`, `refresh`, [DecisionTests](Selectd/PhotoCleanerTests/DecisionTests.swift)의 `movesLog`, `widgetTaps` |
| 앱과 위젯에서 거의 동시에 정해도 서로의 결정을 되돌리거나 덮어쓰지 않는다. | 기록은 [DecisionLog](Selectd/Selectd/Core/Services/DecisionLog.swift)의 `locked` 안에서만 읽고 쓴다. [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)의 `commit`이 쓰기 직전에 바뀐 기록을 다시 읽는다. [DecisionTests](Selectd/PhotoCleanerTests/DecisionTests.swift)의 `undoAfterWidget`, `undoTwiceAfterWidget`, `failedUndoAfterWidget`, `replacedLog`, `decideAfterWidget`, `widgetKeepsAppDecision`, `tornWidget`, `lockedWrites`, `waitsForWidget`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `widgetTakesNext`, `widgetTrashedFirst`, `undoneByWidget` |
| 위젯은 화면에 나온 사진만 정하고 스크린샷은 띄우지 않는다. | [Deck](Selectd/Selectd/Core/Services/Deck.swift)의 `isPending`, [LibraryTests](Selectd/PhotoCleanerTests/LibraryTests.swift)의 `widgetDeck`. 누르는 동작은 [SortWidget](Selectd/SelectdWidget/SortWidget.swift)의 `DecideIntent`에 있고 자동 검사가 없어 시뮬레이터 홈 화면에서 눌러 본다. |
| 위젯은 어느 크기, 어느 기기에서도 빈칸으로 남지 않는다. | iOS가 위젯 크기에 비해 큰 사진을 거부한다. 위젯은 [Deck](Selectd/Selectd/Core/Services/Deck.swift)의 `WidgetPicture`만 그릴 수 있고, 그 값은 위젯 크기를 받아야 만들어진다. [LibraryTests](Selectd/PhotoCleanerTests/LibraryTests.swift)의 `widgetPicture`. 배치를 고치면 iPhone SE 시뮬레이터에서도 세 크기를 올려 본다. |
| 왼쪽으로 밀면 버리고 오른쪽으로 밀면 남긴다. 위아래로 치우친 손짓으로는 아무것도 정하지 않는다. | [SwipeMotion](Selectd/Selectd/Features/Feed/SwipeMotion.swift), [GestureTests](Selectd/PhotoCleanerTests/GestureTests.swift)의 `directions`, `flicks`, `moves`, `tilt` |
| 밀 때 색은 넘기는 사진에만 스민다. 민 거리만큼 서서히 진해지고 손을 놓는 순간 번쩍이지 않는다. 휴지통과 체크는 다음 사진 위에 놓이지 않는다. | [SwipeMotion](Selectd/Selectd/Features/Feed/SwipeMotion.swift)의 `tint`, `sign`. [GestureTests](Selectd/PhotoCleanerTests/GestureTests.swift)의 `tint`, `sign`은 민 거리에 따른 진하기와 표시의 가로 자리만 검사한다. 색이 사진 밖으로 나가지 않는지, 손을 놓는 순간 번쩍이지 않는지, 빠르게 되던져 취소할 때 반대쪽 표시가 비치지 않는지는 시뮬레이터에서 장면별로 본다. |
| 밀 때 뒤에 깔린 사진과 실제로 넘어가는 사진이 같다. 큰 보관함에서도 프레임마다 다시 찾지 않는다. | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)의 `destination(after:)`, `ahead`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `previewMatches`, `previewIsRemembered`, `largeRoll` |
| 앞으로 볼 사진을 실제로 넘어갈 순서대로 미리 받는다. | [PhotoLibraryService](Selectd/Selectd/Core/Services/PhotoLibraryService.swift)의 `fetchAhead`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `queue`. |
| 화면에서 본 사진만 버린다. 빈칸으로 보이거나 앞 사진 뒤에 가려진 사진은 버려지지 않는다. 목록 아래쪽까지 전체 선택한 사진은 직접 고른 것으로 본다. | [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)의 `trash`가 `ReviewedPhoto`만 받고, 그 값은 [SeenPhotos](Selectd/Selectd/Core/Services/SeenPhotos.swift)만 만든다. 다른 길로 버리는 코드는 빌드되지 않는다. [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `unseenPhotosStay`, `blankPhotosStaySelected`, [LibraryTests](Selectd/PhotoCleanerTests/LibraryTests.swift)의 `hiddenPhotoIsNotSeen`, `homeCovers`, [GestureTests](Selectd/PhotoCleanerTests/GestureTests.swift)의 `coveredStage` |
| 사진이 흐린 채로 멈추지 않는다. 화면에서 사라지면 요청을 멈추고, 돌아오거나 iCloud에서 받다가 끊기면 다시 받는다. | 사진 요청은 [PhotoLibraryService](Selectd/Selectd/Core/Services/PhotoLibraryService.swift)의 `images`로만 받고, 화면은 요청 번호를 들고 있지 않는다. [LibraryTests](Selectd/PhotoCleanerTests/LibraryTests.swift)의 `sharpensInTheEnd` |
| 비슷한 장면 열 장은 한 묶음이 되고 다른 장면은 섞이지 않는다. | [PhotoSurvey](Selectd/Selectd/Core/Services/PhotoSurvey.swift)의 `Likeness`, [PlaceTests](Selectd/PhotoCleanerTests/PlaceTests.swift)의 `driftingScene`, `mixedScenes`. 닮은 정도의 기준값은 실기기에서만 확인할 수 있다. |
| 비슷한 사진에서 몇 장을 지워도 보던 묶음은 제자리에 있다. 순서는 화면을 다시 열 때만 바뀐다. | [LookAlikesView](Selectd/Selectd/Features/LookAlikes/LookAlikesView.swift)의 `SteadyGroups`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `lookAlikesStayInPlace` |
| 여행과 장소는 보자마자 어디인지 떠올라야 한다. | [PlaceTests](Selectd/PhotoCleanerTests/PlaceTests.swift)의 `trips`, `areas`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `covers` |
| 하던 날짜나 연도는 홈의 「이어서 정리」에만 나오고 보던 사진부터 이어진다. | [HomePicks](Selectd/Selectd/Features/Home/HomePicks.swift), [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `homeShowsOnce`, `resumeYear` |
| 홈에서 정리한 영상은 용량 합계에서 빠진다. 작은 영상도 모아 본다. 닮은 사진과 이어 찍은 사진을 구분한다. | [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `largeVideos`, `videoPicks`, `scenePicks` |
| 휴지통 숫자는 휴지통 화면에 보이는 사진 수와 같다. | [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)의 `trashed`에서만 숫자와 목록을 얻는다. 남은 기록 전체는 밖에서 읽을 수 없다. [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `trashCount` |
| 동영상만 모은 묶음은 「장」이 아니라 「개」로 센다. | 단위는 [Tally](Selectd/Selectd/App/Tally.swift)에서만 붙인다. [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `tallyUnits` |
| 홈과 달력에서 날짜나 묶음 밑에는 「12장」 대신 찍은 동네와, 아이콘을 붙인 사진 수와 동영상 수를 적는다. 없는 것은 자리도 비우지 않는다. | [Tally](Selectd/Selectd/App/Tally.swift)의 `ShotCounts`, [FeedTests](Selectd/PhotoCleanerTests/FeedTests.swift)의 `shotCounts`, [PlaceTests](Selectd/PhotoCleanerTests/PlaceTests.swift)의 `neighborhood` |
| 펼친 사진은 30장까지 스크롤 없이 한 화면에 들어간다. | [SheetLayout](Selectd/Selectd/Features/Feed/SheetLayout.swift), [GestureTests](Selectd/PhotoCleanerTests/GestureTests.swift), [RollTests](Selectd/PhotoCleanerTests/RollTests.swift) |
| 원본은 휴지통에서 확인한 사진만 지운다. 하나라도 찾을 수 없으면 아무것도 지우지 않는다. | [TrashManager](Selectd/Selectd/Core/Services/TrashManager.swift), [LibraryTests](Selectd/PhotoCleanerTests/LibraryTests.swift)의 `refuseStaleDeletion` |
| 휴지통은 직접 고른 사진만 지운다. 고르기 전에는 삭제 버튼이 없고, 고른 사진이 하나라도 사라지면 선택을 모두 푼다. | [TrashView](Selectd/Selectd/Features/Trash/TrashView.swift)에는 고른 사진을 지우는 버튼 하나만 있다. 거절 목록의 `selectd-trash-preselected`가 전부 고른 상태로 시작하던 예전 방식을 찾는다. |
| 여러 장을 고르는 화면에서 삭제는 오른쪽 위에만 나온다. 고르는 동안에는 아래 메뉴를 숨겨 휴지통이 두 개로 보이지 않게 한다. | [RollGridView](Selectd/Selectd/Features/Grid/RollGridView.swift)의 `PickToolbar`를 격자, 비슷한 사진, 휴지통이 함께 쓴다. 거절 목록의 `selectd-bottom-delete`가 아래에 뜨던 예전 버튼을 찾는다. 아래 메뉴를 숨기는지는 시뮬레이터에서 본다. |
| 시작 버튼, 중복 설명, 나머지를 한꺼번에 지우는 문구를 되살리지 않는다. | [문구 검사](scripts/check_ui_copy.py)가 파일 위치와 수정 방법을 표시한다. 처음 보는 표현과 화면 구성은 직접 검토한다. |
| 스토어 제목에는 그 화면에서 처음 알릴 기능을 쓴다. 위젯은 홈 화면에서 사진을 정리할 수 있다는 점이 중요하다. | [제목 원본](store/titles.json)과 한국어 스토어 문구를 [스토어 검사](scripts/check_store.py)로 확인한다. [회귀 검사](scripts/test_store.py)는 거절된 제목과 같은 단어를 설명에 쓴 경우를 구분한다. 제목을 가려 보고, 그림만으로 알 수 있는 설명은 뺀다. |
| 스토어 제목은 한 줄에 넣고 아이폰 하단까지 보여 준다. | [이미지 제작 도구](scripts/store.swift)가 실제 글꼴로 잰 제목과 기울인 기기의 테두리를 검사한다. [제작 방법](HANDOFF.md#스토어-이미지)에 따라 모아보기에서 장면마다 어떤 기능이 먼저 보이는지 확인한다. |
| 사용자가 거절한 문구와 화면 구성은 다시 넣지 않는다. | LUFFLAB 작업 공간의 `docs/rejected-copy.json`이 원본이고 [사본](scripts/rejected-copy.json)을 CI에서도 검사한다. 거절당하면 원본에 `selectd-` 규칙을 더하고 `python3 scripts/check_ui_copy.py --sync`를 실행한다. 원본과 사본이 다르면 검사가 실패한다. |
| 수와 단위, 원본 삭제, 사진 요청은 정해 둔 파일에서만 한다. | [문구 검사](scripts/check_ui_copy.py)의 `OWNERS` |
| 배포 설정은 지금 프로젝트의 스킴, 버전, 타깃과 맞는다. | [배포 설정 검사](scripts/check_release.py). [배포 워크플로](.github/workflows/deploy.yml)가 업로드 전에 실행한다. |
| 쓰지 않는 화면과 타입을 남기지 않는다. | [문구 검사](scripts/check_ui_copy.py)의 `unused` |
| 문서는 지금 있는 파일, 함수, 테스트만 가리키고 커밋 상태와 테스트 수를 적지 않는다. | [문서 검사](scripts/check_docs.py) |
| 고른 사진에는 체크만 붙이고 손으로 그린 표시를 덧그리지 않는다. | [CheckBadge](Selectd/Selectd/App/CheckBadge.swift) 하나를 격자와 휴지통이 함께 쓴다. 거절 목록의 `selectd-hand-drawn-marks`가 예전 표시를 찾는다. |
| 권한이 없어 생략된 테스트를 구분한다. | [검사 명령](scripts/check.py)의 `require_full_run`이 xcresult의 통과·실패·생략 수를 확인한다. |

새 회귀를 확인했다면 이전 동작으로 실패하는 검사를 먼저 확인하고, 같은 상태를 따로 관리하는 경로가 있는지 살핀다. 실제로 검사하는 범위만 표에 적는다.
