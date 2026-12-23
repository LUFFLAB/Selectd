# Selectd 인수인계

2026년 12월 23일 · `LUFFLAB/Selectd` · `feat/photo-organizer` · 기준 커밋 `ee2e9de`

**현재 작업은 인수인계에서 멈췄다.** 사진을 전체 화면으로 넘기며 정리하는 흐름은 구현했다. 사용자는 전반적인 디자인과 조작의 직관성에 여전히 아쉬움을 표했다. 디자인 승인, 실기기 검증, 출시가 남아 있다.

## 처음 5분

1. 저장소 루트에서 `git status -sb`와 `git log --oneline ee2e9de..HEAD`를 확인한다. 앱 변경은 로컬 브랜치에 있다. 원격 main만 열면 이전 화면이 나온다.
2. [작업 기준](AGENTS.md)을 읽고 `python3 scripts/check.py`를 실행한다. 새 시뮬레이터에서 문구와 앱 테스트를 검사한 뒤 그 기기만 정리한다.
3. `open Selectd/Selectd.xcodeproj`로 열어 **PhotoCleaner** 스킴을 실행한다. 직접 볼 때는 서로 다른 사진과 영상이 든 테스트 보관함을 쓴다. 자동 검사에 쓰는 앱 아이콘 복사본은 조작감을 판단하기 어렵다.
4. 첫 화면에서 세 장을 탭하고 왼쪽을 한 번 눌러 세 번째 사진으로 돌아간다. 그 사진을 왼쪽으로 밀어 삭제한 다음 앱을 다시 연다. **네 번째 사진부터 이어져야 한다.** 삭제한 사진은 앱 휴지통에서 확인한다.

## 사용자가 원한 경험

사진이 보이면 바로 정리할 수 있어야 한다. 200장을 넘긴 사람이 다음에 같은 200장을 다시 보지 않는 것이 핵심이다. 별도의 시작 화면, 조작 설명 문단, 하단에 반복되는 결정 버튼을 여러 차례 거절했다. 조작 결과는 움직이는 사진과 가장자리 피드백으로 알려 준다. 접근성 레이블은 유지한다.

| 조작 | 현재 결과 |
|---|---|
| 사진 가운데 또는 오른쪽 탭 | 현재 사진을 남김으로 저장하고 다음 사진으로 넘어간다. 왼쪽 ⅓은 이전 사진 영역이다. |
| 사진이나 영상 왼쪽 탭 | 같은 세션에서 탭으로 넘긴 순서를 되짚는다. 기존 결정은 유지된다. 다시 본 사진을 밀어 결정을 바꿀 수 있다. |
| 영상 가운데 탭 | 재생과 일시정지를 전환한다. 다음 영상으로 넘어가며 남기는 곳은 오른쪽 ⅓이다. |
| 왼쪽으로 밀기 / 오른쪽으로 밀기 | 앱 휴지통으로 보내기 / 원본 남기기. 단순히 왼쪽을 누르는 동작과 구별한다. |
| 위로 밀기 / 아래로 당기기 | 건너뛰기 / 최근에 밀거나 편집한 작업 실행 취소. 건너뛴 항목은 시계 아이콘으로 다시 연다. |
| 묶음 표지나 비슷한 사진 썸네일 탭 | 그 위치로 이동한다. 사이에 건너간 항목은 처리하지 않는다. |
| 두 손가락으로 오므리기 / 벌리기 | 기본 정리 화면에서 현재 사진을 가운데 둔 격자를 열고, 펼친 사진부터 이어 본다. 격자에서 가로로 쓸어 선택하고 위아래 가장자리에서 스크롤을 이어 간다. |
| 추천에서 비슷한 사진 비교 | 남길 사진을 직접 탭한다. 세 장 이상이면 고른 사진과 다음 후보가 맞붙는다. 마지막 비교 후 나머지는 앱 휴지통으로 들어간다. 여러 장을 남길 수 있고 즐겨찾기를 지울 때는 확인한다. |

처음에는 다른 묶음이 있을 때 날짜 아래에 원형 표지가 보인다. 첫 사진을 넘기면 접히고 날짜를 누르면 다시 열린다. 첫 제스처 시연은 좌우부터 시작한다. 오므리기나 체크 시연 도중 손을 대면 그 순간의 크기와 선택을 이어받는다. 동작 줄이기와 VoiceOver가 켜져 있으면 시연을 생략한다.

## 어디를 고칠지

| 화면 또는 데이터 | 구현과 주의점 |
|---|---|
| 앱 진입 | [RootView](Selectd/Selectd/App/RootView.swift)에서 권한 상태를 보고 [MainTabView](Selectd/Selectd/App/MainTabView.swift)로 들어간다. 정리와 추천은 [OrganizeView](Selectd/Selectd/Features/Organize/OrganizeView.swift)의 두 모드다. 정리는 전체 화면이고 닫으면 추천으로 간다. 설정은 더 보기에서 연다. |
| 사진과 영상 | [PrintDeck](Selectd/Selectd/Features/Organize/PrintDeck.swift), [HomeViewModel](Selectd/Selectd/Features/Home/HomeViewModel.swift), [ClipDeckView](Selectd/Selectd/Features/Clips/ClipDeckView.swift)가 [StoryProgress](Selectd/Selectd/Features/Organize/ReviewSession.swift)를 공유한다. 뒤로 갈 목록과 앞으로 다시 볼 목록은 세션에만 있다. |
| 저장과 복구 | [DecisionManager](Selectd/Selectd/Core/Services/DecisionManager.swift)가 PhotoKit 식별자별 결정을 UserDefaults의 `photo_decisions`에 저장한다. `later_comparisons`는 미룬 비교 묶음이다. 탭은 기본 30건인 실행 취소 기록을 소모하지 않는다. 앱 재실행 때는 남은 사진에서 이어 본다. |
| 추천 | [Moment](Selectd/Selectd/Core/Models/Moment.swift)는 월과 스크린샷 여부를 구분하고 날짜가 달라지거나 촬영 간격이 45분을 넘으면 나눈다. 3장 미만인 구간은 같은 월과 종류 안에서 다시 모은다. 묶음은 최대 12장이다. [MomentSelection](Selectd/Selectd/Core/Models/MomentSelection.swift)은 여러 묶음의 선택 순서를 유지한다. |
| 비슷한 사진 | [SimilarPhotoScanner](Selectd/Selectd/Core/Services/SimilarPhotoScanner.swift)는 추천에서 일반 사진 최대 3,000장을 살펴보고 30초 이내에 찍힌 후보를 최대 500장 비교한다. [ShotStrip](Selectd/Selectd/Features/Organize/ShotStrip.swift)은 위치 이동, [CompareView](Selectd/Selectd/Features/Organize/CompareView.swift)는 남길 사진 결정이 목적이다. |
| 격자와 선택 | [PhotoPinch](Selectd/Selectd/Features/Organize/PhotoPinch.swift), [PhotoGridLayout](Selectd/Selectd/Features/Organize/PhotoGridLayout.swift), [PhotoRangeGesture](Selectd/Selectd/Features/Organize/PhotoRangeGesture.swift), [BulkDeleteSheet](Selectd/Selectd/Features/Organize/BulkDeleteSheet.swift). 선택한 사진에는 체크만 표시한다. 전체 선택과 닫기는 상단, 삭제 개수와 동작은 하단에 있다. |
| 앨범과 삭제 | [AlbumAddition](Selectd/Selectd/Core/Services/AlbumAddition.swift)은 여러 앨범에 실제로 추가한 항목만 기록해 취소한다. 즐겨찾기와 앨범 추가는 시스템 사진 보관함에 즉시 반영된다. 원본 삭제는 [TrashView](Selectd/Selectd/Features/Trash/TrashView.swift)에서 확인한 뒤 [TrashManager](Selectd/Selectd/Core/Services/TrashManager.swift)가 요청한다. |

## 다음에 확인할 순서

1. **처음 쓰는 사람의 조작을 관찰한다.** 설명 없이 좌측 탭과 좌측 스와이프, 위로 건너뛰기와 아래로 취소하기, 영상 중앙 탭을 구별하는지 본다. 사진 3장과 영상 1장으로 먼저 확인한다. 제스처 시연을 다시 보려면 새 테스트 설치를 쓴다. 시연 여부는 `swipe_preview_step`, `did_preview_photo_pinch`, `did_preview_photo_range`에 남는다.
2. **경계를 확인한다.** 마지막 사진 직후 첫 영상에서 왼쪽을 누르면 사진으로 돌아간다. 영상을 이미 처리한 뒤에는 사진으로 건너가는 조건이 달라진다. [ClipDeckView](Selectd/Selectd/Features/Clips/ClipDeckView.swift)의 `progress.reviewed.isEmpty` 조건을 확인한다. 탭 기록과 스와이프 기록을 합치면 삭제 취소의 의미가 바뀐다.
3. **실기기 범위를 넓힌다.** 제한된 사진 접근 권한 변경, iCloud 원본만 있는 사진, 긴 영상, 큰 글자와 VoiceOver, 발열과 메모리 사용은 이번 인수인계에서 확인하지 못했다. 수만 장에서는 매 결정마다 저장되는 JSON과 `PendingLibrary.load` 비용을 측정한다. 200장 시뮬레이터 결과만으로 성능을 판단하기 어렵다.
4. **배포 전에 버전과 실제 문구를 대조한다.** 아래 로컬 변경 중 릴리스 노트는 가로 선택까지만 설명한다. 저장소의 App Store 이미지는 개편 이전 화면이다.

## 변경과 검증 기록

| 로컬 커밋 | 범위 |
|---|---|
| `2522a13` | 이전 작업의 앱, 리소스, 테스트 82개 파일을 묶은 기준점 |
| `6ac7fde` | 사진과 영상의 탭 기록을 통합하고 건너뛴 사진 재검토를 테스트 |
| `e538f0d` | 오므리기와 가로 선택을 시작할 때 미리보기 상태 전달을 필수로 변경 |
| `4edfa2a` | 거절된 버튼과 문구를 Swift 및 한국어 문자열 카탈로그에서 검사 |
| `36ef620` | 로컬과 GitHub Actions의 검사 명령을 통일하고 생략된 테스트를 검출 |

- Xcode 27.3과 iOS 27.2 시뮬레이터에서 Swift Testing 12개 모음, 99개 통과, 실패 0개, 생략 0개를 확인했다. 서명을 끈 Release 아카이브도 생성했다.
- 별도 시뮬레이터 화면 검사 5건을 통과했다. 200장과 영상 3개를 연속으로 넘기고 재실행해 남김 203건을 확인했다. 돌아가서 삭제한 뒤 재실행, 돌아온 사진에서 격자 선택, 체크 시연 중 가로 선택, 영상 재생과 탭 및 취소도 확인했다.
- 회귀 검증용 사본에서 이전 탭 로직을 실행하면 200장 완료와 미룬 사진 재검토가 실패했다. 이전 오므리기 계산과 체크 초기화를 재현하면 4개 테스트가 실패했다. 예전 두 화면의 소스와 번역에서 거절된 버튼 7곳을 검출했다. 권한이 없을 때 성공으로 표시되던 결과도 5개 생략으로 검출했다.
- 직접 녹화한 예시는 로컬 `.audit/tapkeep/Selectd-TapKeep.mp4`에 있다. `.audit/handoff/`에 검사 로그와 배포 변경 패치를 보관했다. 이 경로와 임시 화면 테스트 도구는 Git에 포함되지 않는다. 저장소의 자동 검사는 문구와 Swift Testing을 실행한다.

## 배포 변경은 별도 보존

인수인계 시점에 이미 수정돼 있던 `Selectd/Selectd.xcodeproj/project.pbxproj`, `Selectd/fastlane/Fastfile`, 8개 언어·지역의 `release_notes.txt`는 커밋에서 분리했다. 이 작업 폴더에는 그대로 있다. 새로 복제한 저장소에서는 해당 차이가 보이지 않는다.

- 프로젝트의 앱 버전은 커밋 기준 1.2.0이고 로컬 수정본은 1.2.6이다. Info.plist에는 1.2.6 및 빌드 8이 적혀 있다. 실제 배포 버전은 이번에 조회하지 않았다.
- 커밋 기준 Fastfile은 예전 스킴을 가리킨다. 로컬 수정본은 PhotoCleaner 스킴과 버전 인자를 사용한다. 변경 확인 명령은 `git diff -- Selectd/Selectd.xcodeproj/project.pbxproj Selectd/fastlane`이다.
- 배포 워크플로는 버전을 올리고 App Store 심사 제출과 자동 출시까지 요청한다. 이번 작업에서는 원격 푸시, 원격 CI, 서명, 업로드, 심사 제출을 실행하지 않았다.
