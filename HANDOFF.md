# Selectd 인수인계

2026년 12월 24일 · `LUFFLAB/Selectd` · `feat/photo-organizer` · 기준 커밋 `c9a18f2`

**홈과 아래 메뉴를 새로 만들어 로컬에 커밋했다.** 원격에는 푸시하지 않았다. 디자인 승인과 출시가 남아 있다.

출시 전에 고칠 문제가 세 가지 있다. 코드를 읽어 찾았고 화면에서 재현하지는 않았다.

- 휴지통에서 고른 사진 일부가 사진 앱에서 먼저 사라지면, 다시 고르게 하지 않고 남은 사진만 삭제 대상으로 둔다([TrashView](Selectd/Selectd/Features/Trash/TrashView.swift)의 `gather`).
- 이어 찍은 사진이 아닌 격자에서는 아직 화면에 나오지 않은 사진도 전체 선택으로 앱 휴지통에 담긴다([RollGridView](Selectd/Selectd/Features/Grid/RollGridView.swift)의 `decide`).
- 정리 화면 뒤에 깔린 다음 사진도 본 사진으로 기록한다([ShotImage](Selectd/Selectd/Features/Feed/ShotImage.swift)의 `markSeen`).

## 처음 5분

1. 저장소 루트에서 `git status -sb`를 확인한다. 새 화면은 `6d1cb03` 다음 커밋부터 들어 있다. 원격 main만 열면 이전 화면이 나온다.
2. [작업 기준](AGENTS.md)을 읽고 `python3 scripts/check.py`를 실행한다. 새 시뮬레이터에서 문구와 앱 테스트를 검사한 뒤 그 기기만 정리한다.
3. `open Selectd/Selectd.xcodeproj`로 열어 **PhotoCleaner** 스킴을 실행한다. 직접 볼 때는 연달아 찍은 사진과 영상이 든 테스트 보관함을 쓴다.
4. 홈의 「최근」에서 하루를 눌러 연다. 세 장을 탭하고 네 번째를 왼쪽으로 민 뒤 왼쪽 아래 홈 버튼으로 나간다. 앱을 껐다 켜고 정리 탭을 누르면 **다섯 번째 사진부터 이어져야 한다.** 버린 사진은 오른쪽 아래 휴지통에서 확인한다.

## 사용자가 원한 경험

앱이 갤러리 정리를 실제로 도와준다고 느껴야 한다. 홈은 앱스토어나 스포티파이처럼 지울 만한 것을 여러 모양으로 권하고, 200장을 넘긴 사람은 같은 200장을 다시 보지 않는다. 달력이 메인인 홈, 말을 거는 제목, 큰 글자, 조작 설명, 사진보다 튀는 장식은 거절했다.

| 홈의 자리 | 내용 |
|---|---|
| 위쪽 배너 | 지난해 오늘, 비슷한 사진, 큰 동영상, 여행, 가장 많이 찍은 날. 날마다 맨 앞이 바뀐다. |
| 낮은 칸 | 하던 묶음, 비슷한 사진, 큰 동영상, 스크린샷 |
| 세로 카드 | 50MB가 넘는 동영상을 큰 것부터 |
| 여행, 장소 | 처음부터 끝까지 고르게 고른 사진 세 장, 아는 이름, 시기. 지도에 핀을 놓은 방식은 겹쳐서 알아볼 수 없어 뺐다. |
| 연도, 최근 | 지난해까지의 연도와 최근 날짜 여섯 개 |

아래 메뉴는 홈, 정리, 설정이고 휴지통은 오른쪽에 떨어져 있다. 달력은 홈 오른쪽 위에서 연다.

**정리 화면은 언제나 한 장이고 손짓의 뜻이 바뀌지 않는다.** 정리하는 동안에는 아래 메뉴가 접혀 왼쪽 홈, 가운데 되돌리기, 오른쪽 휴지통만 남는다.

| 조작 | 현재 결과 |
|---|---|
| 탭, 오른쪽으로 밀기 | 남기고 다음으로 간다. 밀면 오른쪽에서 초록색이 번진다. |
| 왼쪽으로 밀기 | 앱 휴지통에 담고 다음으로 간다. 왼쪽에서 빨간색이 번진다. |
| 왼쪽 탭(화면 너비의 28%) | 이전 사진으로 간다. 결정은 그대로다. |
| 위아래로 밀기 | 아무 일도 하지 않고 제자리로 돌아온다. |
| 누르고 있기 | 손가락 아래를 확대한다. 영상은 누르는 동안 멈춘다. |
| 겹친 사진 아이콘과 장수 | 12초 안에 이어 찍은 사진 가운데 아직 정하지 않은 것만 펼친다. |
| 격자에서 탭 / 쓸기 | 한 장 / 여러 장을 체크한다. 골랐을 때만 가운데 아래에 삭제와 남기기가 나온다. |
| 오므리기, 왼쪽 위 격자 버튼 | 보던 묶음의 격자를 연다. |
| 비슷한 사진에서 길게 누르기 | 초점을 볼 수 있게 크게 보여 준다. |

처음 정리 화면을 열면 사진이 좌우로 한 번 움직이며 버리기와 남기기를 보여 준다. 하루를 끝내면 다음 날로 이어지고, 홈에서 고른 묶음을 끝내면 홈으로 돌아간다.

움직임의 수치는 [SwipeMotion](Selectd/Selectd/Features/Feed/SwipeMotion.swift)과 [FeedStage](Selectd/Selectd/Features/Feed/FeedStage.swift)의 `send`, `settle`, `enter`, `SwipeWash`에 있다.

출시된 버전과 달라진 점이 있다. 결정을 미루던 위쪽 밀기와 마지막 작업을 취소하던 아래쪽 밀기는 없앴다. 영상 가운데를 탭하면 재생을 멈추는 대신 다음으로 간다. 비슷한 사진 맞대결, 미루기, 앨범 둘러보기와 앨범 삭제는 없앴다. 예전에 미뤄 둔 사진은 아직 정하지 않은 사진으로 다시 나온다.

## 어디를 고칠지

| 화면 또는 데이터 | 구현과 주의점 |
|---|---|
| 앱 진입과 이동 | [RootView](Selectd/Selectd/App/RootView.swift)가 권한을 보고 [MainView](Selectd/Selectd/App/MainView.swift)로 보낸다. 탭, 정리 화면, 격자 사이의 이동은 MainView에 있다. |
| 홈 | [HomePicks](Selectd/Selectd/Features/Home/HomePicks.swift)가 권할 묶음을 고르고 [HomeView](Selectd/Selectd/Features/Home/HomeView.swift)가 모양을 정한다. |
| 비슷한 사진 | [PhotoSurvey](Selectd/Selectd/Core/Services/PhotoSurvey.swift)가 기기 안에서 Vision으로 장면을 견준다. 10분 안에 찍은 앞뒤 12장과 견주고, 묶음 안의 어느 한 장과 닮으면 함께 묶는다. 시뮬레이터는 이 계산을 하지 못해 비슷한 사진이 나오지 않는다. |
| 여행과 장소 | [Places](Selectd/Selectd/Core/Models/Places.swift)가 해마다 생활권을 찾고 60km 밖에서 찍은 사진을 여행으로 묶는다. [PlaceNames](Selectd/Selectd/Core/Services/PlaceNames.swift)는 묶음 가운데 좌표를 100m쯤으로 뭉개 Apple 지도에 이름을 묻는다. |
| 정리 화면 | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)이 보는 날과 사진을 정한다. 다음 자리는 `destination(after:)`에서만 계산한다. [FeedStage](Selectd/Selectd/Features/Feed/FeedStage.swift)는 손짓과 카드의 움직임, [FeedView](Selectd/Selectd/Features/Feed/FeedView.swift)는 위아래 버튼이다. |
| 체크와 햅틱 | [CheckBadge](Selectd/Selectd/App/CheckBadge.swift), [Haptic](Selectd/Selectd/App/Haptic.swift) |
| 하루와 이어 찍은 사진 | [Roll](Selectd/Selectd/Core/Models/Roll.swift). 촬영 시각만 쓴다. |
| 결정 저장 | [DecisionLog](Selectd/Selectd/Core/Services/DecisionLog.swift)가 조작마다 한 줄씩 덧붙이고 [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)가 읽는다. 예전 UserDefaults의 `photo_decisions`는 처음 한 번 옮기고 지우지 않는다. |
| 사진과 영상 읽기 | [PhotoLibraryService](Selectd/Selectd/Core/Services/PhotoLibraryService.swift), [ShotImage](Selectd/Selectd/Features/Feed/ShotImage.swift), [ClipPlayback](Selectd/Selectd/Features/Clips/ClipPlayback.swift). iCloud에만 있는 사진은 한 장에 0.4초쯤 걸려 앞으로 볼 30장을 가까운 순서대로 세 장씩 받아 둔다. |
| 격자와 달력 | [RollGridView](Selectd/Selectd/Features/Grid/RollGridView.swift), [CalendarView](Selectd/Selectd/Features/Calendar/CalendarView.swift) |
| 원본 삭제 | [TrashView](Selectd/Selectd/Features/Trash/TrashView.swift)에서 체크한 사진만, 체크하지 않았으면 전부 되돌리거나 지운다. [TrashManager](Selectd/Selectd/Core/Services/TrashManager.swift)가 iOS 확인창을 거쳐 삭제를 요청한다. |

## 다음에 확인할 순서

1. **처음 쓰는 사람을 관찰한다.** 홈에서 무엇부터 누르는지, 설명 없이 왼쪽으로 밀어 버리는지, 이어 찍은 사진을 만났을 때 펼쳐 보는지 본다.
2. **실기기에서 확인한다.** 손맛과 햅틱, 발열과 메모리, 수만 장 보관함, 느린 통신에서 iCloud 사진을 받는 동안의 화면은 확인하지 못했다.
3. **남은 한계를 판단한다.** 원본을 지운 직후 저장 공간이 없어 기록을 고치지 못하면, 사진 앱에서 되살린 사진이 앱 휴지통에 다시 나타난다. 원본 삭제에는 언제나 iOS 확인이 필요하다.
4. **배포 전에 버전과 문구를 대조한다.** 릴리스 노트와 저장소의 App Store 이미지는 이전 화면을 설명한다.

## 검증 기록

- `scripts/check.py`로 Swift Testing 7개 모음, 74개를 실행해 모두 통과했다.
- iPhone SE와 17 Pro 시뮬레이터에서 홈, 비슷한 사진, 격자, 정리, 휴지통, 달력을 직접 조작했다. 17 Pro에서는 다크 모드도 봤다. 비슷한 사진은 시뮬레이터 사진을 같은 기준으로 Mac에서 묶어 넣고 봤다.
- iPhone 16 Plus 실기기에서 숫자만 쟀다. 400장을 견주는 데 3.5초가 걸렸다. 무작위로 고른 두 장은 98%가 0.8보다 멀었고 3초 안에 찍은 두 장은 90%가 0.55보다 가까웠다. 0.7초에 한 장씩 볼 때 첫 장은 0.08초 만에, 그 뒤 24장은 기다림 없이 선명했다.
- 권한을 일부만 주었다가 늘리기, 앨범 추가와 취소, 공유, 시스템 삭제 승인은 12월 23일 화면에서 확인했고 이번에 다시 하지 않았다.
- 캡처와 조작 영상은 로컬 `.audit/deck/`에 있다. Git에는 포함되지 않는다.

## 배포 변경은 별도 보존

인수인계 시점에 이미 수정돼 있던 `Selectd/Selectd.xcodeproj/project.pbxproj`, `Selectd/fastlane/Fastfile`, 8개 언어·지역의 `release_notes.txt`는 커밋에서 분리했다. 이 작업 폴더에는 그대로 있다. 새로 복제한 저장소에서는 해당 차이가 보이지 않는다.

- 프로젝트의 앱 버전은 커밋 기준 1.2.0이고 로컬 수정본은 1.2.6이다. Info.plist에는 1.2.6 및 빌드 8이 적혀 있다. 실제 배포 버전은 이번에 조회하지 않았다.
- 커밋 기준 Fastfile은 예전 스킴을 가리킨다. 로컬 수정본은 PhotoCleaner 스킴과 버전 인자를 사용한다. 변경 확인 명령은 `git diff -- Selectd/Selectd.xcodeproj/project.pbxproj Selectd/fastlane`이다.
- 배포 워크플로는 버전을 올리고 App Store 심사 제출과 자동 출시까지 요청한다. 이번 작업에서는 원격 푸시, 원격 CI, 서명, 업로드, 심사 제출을 실행하지 않았다.
