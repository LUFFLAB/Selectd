# Selectd 인수인계

2026년 12월 23일 · `LUFFLAB/Selectd` · `feat/photo-organizer` · 기준 커밋 `6d1cb03`

**화면과 조작을 처음부터 다시 만들어 로컬 브랜치에 커밋했다.** 원격에는 푸시하지 않았다. 시뮬레이터에서 사진 400개로 확인했다. 디자인 승인, 실기기 확인, 출시가 남아 있다.

## 처음 5분

1. 저장소 루트에서 `git status -sb`를 확인한다. 새 화면은 `6d1cb03` 다음 커밋부터 들어 있다. 원격 main만 열면 이전 화면이 나온다.
2. [작업 기준](AGENTS.md)을 읽고 `python3 scripts/check.py`를 실행한다. 새 시뮬레이터에서 문구와 앱 테스트를 검사한 뒤 그 기기만 정리한다.
3. `open Selectd/Selectd.xcodeproj`로 열어 **PhotoCleaner** 스킴을 실행한다. 직접 볼 때는 연달아 찍은 사진과 영상이 든 테스트 보관함을 쓴다.
4. 사진 세 장을 탭하고 네 번째를 왼쪽으로 민다. 앱을 껐다 켜면 **다섯 번째 사진부터 이어져야 한다.** 버린 사진은 날짜를 눌러 달력을 연 뒤 휴지통에서 확인한다.

## 사용자가 원한 경험

앱을 열면 바로 정리할 사진이 보여야 한다. 200장을 넘긴 사람이 다음에 같은 200장을 다시 보지 않는 것이 핵심이다. 시작 화면, 조작 설명 문단, 하단에 반복되는 결정 버튼, 사진보다 튀는 카드와 통계는 여러 차례 거절했다.

하루 치 사진이 필름 한 롤이다. 넘기면 남고, 직접 고른 사진만 버린다. 표시는 인화지에 색연필로 그린 모양을 쓴다. **노란 동그라미는 남김, 빨간 X는 버림**이며 두 색을 다른 뜻으로 쓰지 않는다.

| 조작 | 현재 결과 |
|---|---|
| 낱장 탭, 위로 밀기, 오른쪽으로 밀기 | 남기고 다음으로 간다. |
| 낱장 왼쪽 탭(화면 너비의 28%), 아래로 밀기 | 이전 사진으로 간다. 결정은 그대로다. |
| 낱장 왼쪽으로 밀기, 휴지통 | 앱 휴지통에 담고 다음으로 간다. |
| 누르고 있기 | 손가락 아래를 확대한다. 영상은 누르는 동안 멈춘다. |
| 여러 컷이 모인 장면에서 탭 / 쓸기 | 노란 동그라미 / 빨간 X. 12초 안에 이어 찍은 사진을 최대 30장까지 한 화면에 모은다. |
| 장면에서 휴지통 | X가 있는 컷만 버린다. X가 없으면 동그라미 밖의 컷에 X만 그리고, 다시 눌러야 버린다. 숫자는 X의 개수다. |
| 장면에서 화살표, 위로 밀기 | 직접 쓸어 X를 친 컷은 버리고 나머지는 남긴다. 휴지통이 X만 그려 둔 컷은 정하지 않으며 나중에 다시 나온다. |
| 필름 문지르기 | 그날의 다른 사진으로 간다. 건너뛴 사진은 정하지 않으며 그날이 끝나기 전에 다시 나온다. |
| 오므리기, 오른쪽 위 격자 버튼 | 그날의 격자를 연다. 가로로 쓸어 여러 장을 고른다. |
| 날짜 | 달력을 연다. 정리한 만큼 날짜 칸에 색이 찬다. 스크린샷, 동영상, 휴지통, 지난해 오늘은 달력 아래에 있다. |

보여 주는 순서는 하던 날, 지난해들의 오늘, 최근 날짜다. 하루에 여섯 장 이상 남기면 끝에 남긴 사진을 모아 보여 주고 다음 날 사진이 아래에 걸쳐 보인다.

이전 버전과 달라진 점이 있다. 예전에 결정을 미루던 위쪽은 다음으로, 마지막 작업을 취소하던 아래쪽은 이전으로 바뀌었다. 영상 가운데를 탭하면 재생을 멈추는 대신 다음으로 간다. 추천 탭, 비슷한 사진 맞대결, 미루기, 앨범 둘러보기와 앨범 삭제는 없앴다. 예전에 미뤄 둔 사진은 아직 정하지 않은 사진으로 다시 나온다.

## 어디를 고칠지

| 화면 또는 데이터 | 구현과 주의점 |
|---|---|
| 앱 진입과 이동 | [RootView](Selectd/Selectd/App/RootView.swift)가 권한을 보고 [MainView](Selectd/Selectd/App/MainView.swift)로 보낸다. 사진, 격자, 달력 사이의 이동은 MainView에 있다. |
| 넘기기 | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)이 보는 날과 장면을 정한다. 다음 자리는 `destination(after:)`에서만 계산한다. [FeedStage](Selectd/Selectd/Features/Feed/FeedStage.swift)는 손짓과 움직임, [FeedView](Selectd/Selectd/Features/Feed/FeedView.swift)는 위아래 버튼이다. |
| 표시와 햅틱 | [Grease](Selectd/Selectd/App/Grease.swift) |
| 하루와 장면 | [Roll](Selectd/Selectd/Core/Models/Roll.swift). 기기에서 사진을 분석하지 않고 촬영 시각만 쓴다. |
| 결정 저장 | [DecisionLog](Selectd/Selectd/Core/Services/DecisionLog.swift)가 조작마다 한 줄씩 덧붙이고 [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)가 읽는다. 예전 UserDefaults의 `photo_decisions`는 처음 한 번 옮기고 지우지 않는다. |
| 사진과 영상 읽기 | [PhotoLibraryService](Selectd/Selectd/Core/Services/PhotoLibraryService.swift), [ShotImage](Selectd/Selectd/Features/Feed/ShotImage.swift), [ClipPlayback](Selectd/Selectd/Features/Clips/ClipPlayback.swift) |
| 격자와 달력 | [RollGridView](Selectd/Selectd/Features/Grid/RollGridView.swift), [CalendarView](Selectd/Selectd/Features/Calendar/CalendarView.swift) |
| 원본 삭제 | [TrashView](Selectd/Selectd/Features/Trash/TrashView.swift)에서 동그라미 친 사진만 살린다. [TrashManager](Selectd/Selectd/Core/Services/TrashManager.swift)가 iOS 확인창을 거쳐 삭제를 요청한다. |

## 다음에 확인할 순서

1. **처음 쓰는 사람을 관찰한다.** 설명 없이 낱장을 밀어 보는지, 장면에서 동그라미와 X를 구별하는지, 휴지통이 두 번에 나뉘어 동작하는 이유를 알아채는지 본다.
2. **실기기에서 확인한다.** 햅틱, 발열과 메모리, 수만 장 보관함, iCloud 원본만 있는 사진, 진짜 스크린샷 모음은 시뮬레이터에서 확인하지 못했다.
3. **남은 한계를 판단한다.** 원본을 지운 직후 저장 공간이 없어 기록을 고치지 못하면, 사진 앱에서 되살린 사진이 앱 휴지통에 다시 나타난다. 원본 삭제에는 언제나 iOS 확인이 필요하다.
4. **배포 전에 버전과 문구를 대조한다.** 릴리스 노트와 저장소의 App Store 이미지는 이전 화면을 설명한다.

## 검증 기록

- 바꾸기 전 커밋에서 Swift Testing 99개가 통과했다. 없앤 화면을 검사하던 9개 파일은 지우고 새 동작을 검사하는 5개 파일을 썼다.
- 새 코드에서 `scripts/check.py`로 Swift Testing 6개 모음, 59개 통과, 실패 0개, 생략 0개를 확인했다.
- iPhone SE, 17 Pro, 17 Pro Max 시뮬레이터에서 직접 조작했다. 196장을 섞어 넘기며 두 번 다시 켰을 때 남은 장수와 저장 기록이 맞았다. 빠르게 밀기 30번, 버린 직후 휴지통 누르기, 권한을 일부만 주었다가 늘리기, 앨범 추가와 취소, 사진과 영상 공유, 시스템 삭제 취소와 승인도 확인했다.
- 캡처와 조작 영상은 로컬 `.audit/roll/`에 있다. Git에는 포함되지 않는다.

## 배포 변경은 별도 보존

인수인계 시점에 이미 수정돼 있던 `Selectd/Selectd.xcodeproj/project.pbxproj`, `Selectd/fastlane/Fastfile`, 8개 언어·지역의 `release_notes.txt`는 커밋에서 분리했다. 이 작업 폴더에는 그대로 있다. 새로 복제한 저장소에서는 해당 차이가 보이지 않는다.

- 프로젝트의 앱 버전은 커밋 기준 1.2.0이고 로컬 수정본은 1.2.6이다. Info.plist에는 1.2.6 및 빌드 8이 적혀 있다. 실제 배포 버전은 이번에 조회하지 않았다.
- 커밋 기준 Fastfile은 예전 스킴을 가리킨다. 로컬 수정본은 PhotoCleaner 스킴과 버전 인자를 사용한다. 변경 확인 명령은 `git diff -- Selectd/Selectd.xcodeproj/project.pbxproj Selectd/fastlane`이다.
- 배포 워크플로는 버전을 올리고 App Store 심사 제출과 자동 출시까지 요청한다. 이번 작업에서는 원격 푸시, 원격 CI, 서명, 업로드, 심사 제출을 실행하지 않았다.
