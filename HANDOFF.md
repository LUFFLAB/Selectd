# Selectd 인수인계

출시된 앱은 이전 화면이고, 이 문서는 `feat/photo-organizer`에서 새로 만든 화면을 설명한다. 디자인 승인과 출시가 남아 있다.

## 처음 5분

1. 저장소 루트에서 `git status -sb`를 확인한다. 새 화면은 `6d1cb03` 다음 커밋부터 들어 있다. 원격 main만 열면 이전 화면이 나온다.
2. [작업 기준](AGENTS.md)을 읽고 `python3 scripts/check.py`를 실행한다. 새 시뮬레이터에서 문구와 앱 테스트를 검사한 뒤 그 기기만 정리한다.
3. `open Selectd/Selectd.xcodeproj`로 열어 **PhotoCleaner** 스킴을 실행한다. 직접 볼 때는 연달아 찍은 사진과 영상이 든 테스트 보관함을 쓴다.
4. 홈의 「날짜별」에서 사진이 다섯 장 이상 있는 날을 연다. 세 장을 탭하고 네 번째를 왼쪽으로 민 뒤 왼쪽 아래 홈 버튼으로 나간다. 앱을 껐다 켜고 정리 탭의 아래 막대를 누르면 **다섯 번째 사진부터 이어져야 한다.** 버린 사진은 오른쪽 아래 휴지통에서 확인한다.

## 사용자가 원한 경험

앱이 갤러리 정리를 실제로 도와준다고 느껴야 한다. 홈은 앱스토어나 스포티파이처럼 지울 만한 것을 여러 모양으로 권하고, 200장을 넘긴 사람은 같은 200장을 다시 보지 않는다. 달력이 메인인 홈, 말을 거는 제목, 큰 글자, 조작 설명, 사진보다 튀는 장식은 거절했다.

홈 맨 위의 카드는 옆으로 넘겨 본다. 비슷한 사진, 동영상, 스크린샷에 이어 예년의 오늘, 많이 찍은 날, 여행 순으로 최대 다섯 장까지 보여 준다. 위에서 권한 날짜와 여행은 아래 목록에서 뺀다. 한 장이면 넘김 표시가 없고, 없으면 다음 항목이 맨 위로 온다.

| 홈의 자리 | 내용 |
|---|---|
| 이어서 정리 | 정리하다 나온 사진부터 다시 연다. 같은 묶음은 아래에서 뺀다. |
| 비슷한 사진 | 닮은 장면의 수와 남은 사진 수를 함께 보여 준다. 닮은 장면이 없으면 촬영 간격이 짧은 사진을 「연속 사진」으로 모은다. |
| 동영상 | 50MB 이상인 동영상부터 용량순으로 모은다. 큰 영상이 없으면 남은 영상을 보여 준다. 크기를 모두 알 때만 합계를 적는다. |
| 스크린샷 | 표지를 누르면 남은 스크린샷을 한꺼번에 고를 수 있다. |
| 날짜별 | 최근 날짜를 옆으로 넘겨 본다. 달력에서는 다른 날짜도 고를 수 있다. |
| 여행, 장소, 연도 | 여행과 장소에는 처음부터 끝까지 고르게 고른 사진과 기간을 표시한다. 연도는 지난해부터 거슬러 올라간다. |

날짜와 묶음 밑에는 「12장」 대신 그날 가장 많이 찍은 동네, 사진 수, 동영상 수를 아이콘과 함께 적는다. 위치를 남기지 않은 날은 수만 나온다.

아래 메뉴는 홈, 정리, 설정이고 휴지통은 오른쪽에 떨어져 있다.

정리 탭은 언제나 달력을 연다. 하던 묶음이 있으면 음악 앱의 재생 막대처럼 메뉴 위에 붙고, 없으면 다음에 정리할 날이 붙는다. 홈 오른쪽 위의 달력 버튼도 같은 화면으로 간다. 휴지통은 사진 앱처럼 「선택」을 누르거나 옆으로 쓸어 고르고, 고른 뒤에만 오른쪽 위에 빨간 휴지통이 나온다. 고른 수는 제목에 적는다. 사진이나 동영상을 길게 누르면 선택을 바꾸지 않고 크게 본다.

**정리 화면은 언제나 한 장이고 손짓의 뜻이 바뀌지 않는다.** 정리하는 동안에는 아래 메뉴가 접혀 왼쪽에 고르던 탭(홈 또는 정리), 가운데 되돌리기, 오른쪽 휴지통만 남는다. 왼쪽 버튼을 누르면 고르던 화면으로 돌아간다.

| 조작 | 현재 결과 |
|---|---|
| 탭, 오른쪽으로 밀기 | 남기고 다음으로 간다. 밀면 사진 오른쪽에 초록빛이 스미고 체크가 그려진다. |
| 왼쪽으로 밀기 | 앱 휴지통에 담고 다음으로 간다. 사진 왼쪽에 붉은빛이 스미고 휴지통 뚜껑이 열린다. |
| 왼쪽 탭(화면 너비의 28%) | 이전 사진으로 간다. 결정은 그대로다. |
| 위아래로 밀기 | 아무 일도 하지 않고 제자리로 돌아온다. |
| 누르고 있기 | 손가락 아래를 확대한다. 영상은 누르는 동안 멈춘다. |
| 겹친 사진과 「연속 사진」 | 12초 안에 이어 찍은 사진 가운데 아직 정하지 않은 것만 펼친다. |
| 격자에서 탭 / 쓸기 | 한 장 / 여러 장을 체크한다. 골랐을 때만 오른쪽 위에 빨간 휴지통이 나온다. 고르는 동안에는 아래 메뉴를 숨긴다. 고르지 않은 사진은 그대로 남는다. |
| 오므리기, 왼쪽 위 격자 버튼 | 보던 묶음의 격자를 연다. |
| 비슷한 사진에서 지우기 | 묶음은 제자리에서 작아진다. 많이 찍은 순서는 화면을 다시 열 때 새로 매긴다. |
| 비슷한 사진에서 길게 누르기 | 초점을 볼 수 있게 크게 보여 준다. |

처음 정리 화면을 열면 사진이 좌우로 한 번 움직이며 버리기와 남기기를 보여 준다. 하루를 끝내면 다음 날로 이어지고, 홈에서 고른 묶음을 끝내면 홈으로 돌아간다.

움직임의 수치는 [SwipeMotion](Selectd/Selectd/Features/Feed/SwipeMotion.swift)과 [FeedStage](Selectd/Selectd/Features/Feed/FeedStage.swift)의 `send`, `settle`, `enter`, `SwipeTint`, `SwipeSign`에 있다. 색과 표시는 민 거리로만 정해지고, 넘긴 사진과 함께 나가 다음 사진에는 남지 않는다. 덜 밀고 놓은 사진은 제자리를 살짝 지나쳤다가 붙지만, 색과 표시는 지나치지 않고 먼저 사라진다. 동작 줄이기를 켜면 민 사진이 날아가지 않고 그 자리에서 흐려진다.

홈 화면 위젯에서도 한 장씩 정리한다. 작은 크기, 중간 크기, 큰 크기가 있고, 작은 크기와 중간 크기는 사진 가장자리를 조금 잘라 가득 채운다. 지난해 오늘, 없으면 최근 날짜의 사진이 나오고 왼쪽 휴지통은 버리기, 오른쪽 체크는 남기기, 가운데는 되돌리기다. 위젯은 밀 수 없어 버튼만 있다. 넘어가는 움직임은 시뮬레이터에서 보이지 않아 실기기에서 확인해야 한다.

출시된 버전과 달라진 점이 있다. 결정을 미루던 위쪽 밀기와 마지막 작업을 취소하던 아래쪽 밀기는 없앴다. 영상 가운데를 탭하면 재생을 멈추는 대신 다음으로 간다. 비슷한 사진 맞대결, 미루기, 앨범 둘러보기와 앨범 삭제는 없앴다. 즐겨찾기, 앨범에 추가, 공유도 정리와 상관없어 뺐다. 사진 앱에서 할 수 있다. 예전에 미뤄 둔 사진은 아직 정하지 않은 사진으로 다시 나온다.

## 어디를 고칠지

| 화면 또는 데이터 | 구현과 주의점 |
|---|---|
| 앱 진입과 이동 | [RootView](Selectd/Selectd/App/RootView.swift)가 권한을 보고 [MainView](Selectd/Selectd/App/MainView.swift)로 보낸다. 탭, 정리 화면, 격자 사이의 이동은 MainView에 있다. |
| 홈 | [HomePicks](Selectd/Selectd/Features/Home/HomePicks.swift)가 권할 묶음을 고르고 [HomeView](Selectd/Selectd/Features/Home/HomeView.swift)가 모양을 정한다. |
| 비슷한 사진 | [PhotoSurvey](Selectd/Selectd/Core/Services/PhotoSurvey.swift)가 기기 안에서 Vision으로 장면을 견준다. 10분 안에 찍은 앞뒤 12장과 견주고, 묶음 안의 어느 한 장과 닮으면 함께 묶는다. 시뮬레이터에서는 Vision 비교를 검증할 수 없다. [HomePicks](Selectd/Selectd/Features/Home/HomePicks.swift)의 `SceneSource`가 닮은 장면과 촬영 간격으로 묶은 장면을 구분한다. |
| 여행과 장소 | [Places](Selectd/Selectd/Core/Models/Places.swift)가 해마다 생활권을 찾고 60km 밖에서 찍은 사진을 여행으로 묶는다. [PlaceNames](Selectd/Selectd/Core/Services/PlaceNames.swift)는 묶음 가운데 좌표를 100m쯤으로 뭉개 Apple 지도에 이름을 묻는다. 날짜는 홈과 달력 아래 막대에 보이는 날만 묻는다. |
| 정리 화면 | [FeedModel](Selectd/Selectd/Features/Feed/FeedModel.swift)이 보는 날과 사진을 정한다. 다음 자리는 `destination(after:)`에서만 계산한다. [FeedStage](Selectd/Selectd/Features/Feed/FeedStage.swift)는 손짓과 카드의 움직임, [FeedView](Selectd/Selectd/Features/Feed/FeedView.swift)는 위아래 버튼이다. |
| 위젯 | [SortWidget](Selectd/SelectdWidget/SortWidget.swift). App Group `group.com.finn.photoCleaner`와 위젯 ID `com.finn.photoCleaner.widget`의 배포용 프로파일이 있어야 스토어에 올릴 수 있다. |
| 설정 | [SettingsView](Selectd/Selectd/Features/Settings/SettingsView.swift), 화면 모드 미리보기는 [AppearancePicker](Selectd/Selectd/Features/Settings/AppearancePicker.swift) |
| 체크와 햅틱 | [CheckBadge](Selectd/Selectd/App/CheckBadge.swift), [Haptic](Selectd/Selectd/App/Haptic.swift) |
| 본 사진과 숫자 | 앱 휴지통에는 [SeenPhotos](Selectd/Selectd/Core/Services/SeenPhotos.swift)가 내준 사진만 담긴다. 수와 단위는 [Tally](Selectd/Selectd/App/Tally.swift)가 붙인다. |
| 하루와 이어 찍은 사진 | [Roll](Selectd/Selectd/Core/Models/Roll.swift). 촬영 시각만 쓴다. |
| 결정 저장 | [DecisionLog](Selectd/Selectd/Core/Services/DecisionLog.swift)가 조작마다 한 줄씩 덧붙이고 [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)가 읽는다. 위젯과 함께 쓰려고 App Group에 두고, 앱 폴더에 있던 기록은 처음 한 번 옮기고 지우지 않는다. 예전 UserDefaults의 `photo_decisions`는 처음 한 번 옮기고 지우지 않는다. |
| 사진과 영상 읽기 | [PhotoLibraryService](Selectd/Selectd/Core/Services/PhotoLibraryService.swift), [ShotImage](Selectd/Selectd/Features/Feed/ShotImage.swift), [ClipPlayback](Selectd/Selectd/Features/Clips/ClipPlayback.swift). iCloud에만 있는 사진은 한 장에 0.4초쯤 걸려 앞으로 볼 30장을 가까운 순서대로 세 장씩 받아 둔다. |
| 격자와 달력 | [RollGridView](Selectd/Selectd/Features/Grid/RollGridView.swift), [CalendarView](Selectd/Selectd/Features/Calendar/CalendarView.swift) |
| 원본 삭제 | [TrashView](Selectd/Selectd/Features/Trash/TrashView.swift)에서 체크한 사진만 지운다. 되살리는 버튼은 없다. 지운 사진은 iOS의 최근 삭제된 항목에 30일 동안 남는다. [TrashManager](Selectd/Selectd/Core/Services/TrashManager.swift)가 iOS 확인창을 거쳐 삭제를 요청한다. |

## 다음에 확인할 순서

1. **처음 쓰는 사람을 관찰한다.** 홈에서 무엇부터 누르는지, 설명 없이 왼쪽으로 밀어 버리는지, 이어 찍은 사진을 만났을 때 펼쳐 보는지 본다.
2. **실기기에서 확인한다.** 손맛과 햅틱, 발열과 메모리, 수만 장 보관함, 느린 통신에서 iCloud 사진을 받는 동안의 화면은 확인하지 못했다. 사진 요청을 화면 수명에 묶은 뒤의 선명도와, 새 휴지통에서 쓸어 고르는 느낌도 폰에서 다시 봐야 한다.
3. **남은 한계를 판단한다.**
   - 비슷한 사진에서 고르지 않은 사진은 정리 화면에서 넘길 때까지 목록에 계속 보인다. 휴지통에서 한 장만 빼는 방법도 없다. 써 보고 불편한지 묻는다.
   - Vision 분석에 실패한 사진은 비슷한 사진에서 계속 빠질 수 있다. 받아 둔 사진을 iOS가 기기에서 지우면 미리 받기를 건너뛸 수 있다.
   - 여행이 나뉜 직후 앞쪽에서 정한 사진을 되돌리면 그 여행이 아니라 사진을 찍은 날이 열린다. 결정은 제대로 취소된다.
   - 원본을 지운 직후 저장 공간이 없어 기록을 고치지 못하면, 사진 앱에서 되살린 사진이 앱 휴지통에 다시 나타난다. 원본 삭제에는 언제나 iOS 확인이 필요하다.
4. **배포 전에 버전과 문구를 대조한다.** 릴리스 노트와 App Store 이미지가 현재 화면을 설명하는지 확인한다.

## 검증 기록

- iPhone SE와 17 Pro 시뮬레이터에서 홈, 비슷한 사진, 격자, 정리, 휴지통, 달력을 직접 조작했다. 17 Pro에서는 다크 모드도 봤다. 비슷한 사진은 시뮬레이터 사진을 같은 기준으로 Mac에서 묶어 넣고 봤다.
- iPhone 16 Plus 실기기에서 숫자만 쟀다. 400장을 견주는 데 3.5초가 걸렸다. 무작위로 고른 두 장은 98%가 0.8보다 멀었고 3초 안에 찍은 두 장은 90%가 0.55보다 가까웠다. 0.7초에 한 장씩 볼 때 첫 장은 0.08초 만에, 그 뒤 24장은 기다림 없이 선명했다. 선명도는 사진 요청을 화면 수명에 묶기 전에 잰 값이다.
- 권한을 일부만 주었다가 늘리기는 12월 23일 화면에서만 확인했다. 휴지통에서 고르기, iOS 확인창에서 취소와 삭제, 정리 탭과 홈에서 들어가고 나오기는 12월 24일 화면에서 확인했다.
- 캡처와 조작 영상은 로컬 `.audit/deck/`에 있다. Git에는 포함되지 않는다.

## 스토어 이미지

제목은 [store/titles.json](store/titles.json)에서 바꾼다. `python3 scripts/check_store.py`로 문구와 배치를 확인한다. 앱 검사와 배포 전 검사에서도 같은 명령이 실행된다.

1. 캡처 폴더에 `ko`, `en`, `ja`, `zh-Hans`, `zh-Hant` 폴더를 만든다. 각 폴더에 1320×2868 원본을 스와이프, 비슷한 사진, 동영상, 추천, 장소, 위젯 순서로 `1.png`부터 `6.png`까지 넣는다.
2. `python3 scripts/check_store.py --render 캡처_폴더 새_출력_폴더`로 언어별 이미지와 모아보기를 만든다. 원본과 결과물은 Git에서 제외한 `.audit`에 둔다.
3. 캡처를 바꿨다면 [제작 도구](scripts/store.swift)에서 확대한 영역과 동영상 합계가 새 화면에 맞는지 대조한다. 모아보기에서 제목이 사진을 가리지 않는지, 같은 구도만 반복하지 않는지 확인한다.

## 배포 전에

`python3 scripts/check_release.py`가 스킴, 앱과 위젯의 버전, 위젯 프로파일 설정을 대조한다. [배포 워크플로](.github/workflows/deploy.yml)도 업로드 전에 같은 명령을 실행하고, 하나라도 다르면 멈춘다. 이 명령은 아무것도 올리지 않는다.

- 스토어에 나가는 버전은 프로젝트 설정의 `MARKETING_VERSION`이다. fastlane은 Info.plist의 값을 읽고 올리므로 [Fastfile](Selectd/fastlane/Fastfile)이 올린 버전을 빌드에 넘겨야 한다. 앱과 위젯의 값은 모두 같아야 한다.
- 프로파일이 실제로 있는지는 애플 개발자 계정에서만 알 수 있다. 서명, 업로드, 심사 제출은 확인하지 못했다.
- 배포 워크플로는 버전을 올리고 App Store 심사 제출과 자동 출시까지 요청한다.
