# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Selectd** is an iOS photo management app that uses a Tinder-style card swipe interface to help users organize their photo library. Users swipe left to keep photos and right to trash them. The app is written in Swift/SwiftUI targeting iOS 26.0+.

## Build & Run

- Open `Selectd.xcodeproj` in Xcode
- Build: `xcodebuild -project Selectd.xcodeproj -scheme Selectd -sdk iphonesimulator build`
- The app requires **Photos framework** permissions (read/write) — must run on device or simulator with photo library access
- No SPM dependencies or CocoaPods — pure Apple frameworks only (SwiftUI, Photos, MapKit)

## Architecture

### Pattern: MVVM with SwiftUI `@Observable`

All ViewModels and Services use the `@Observable` macro (not `ObservableObject`/`@Published`). They are `@MainActor` annotated and `final class`.

### Dependency Injection via SwiftUI Environment

Four root-level services are created in `SelectdApp` and injected via `.environment()`:
- `PermissionManager` — photo library authorization state
- `PhotoLibraryService` — PHAsset fetching, image loading, album CRUD
- `DecisionManager` — tracks keep/trash decisions per photo (persisted to UserDefaults)
- `TrashManager` — handles permanent deletion via Photos framework

ViewModels are **not** injected via environment. They are created as `@State` in their parent View using the environment services:
```swift
@State private var viewModel: HomeViewModel?
// initialized in .task { } with environment services
```

### Core Data Flow

1. `PhotoLibraryService` fetches `PHAsset` arrays from the Photos framework
2. Assets are wrapped in `PhotoItem` (pairs a `PHAsset` with its `PhotoDecision` state)
3. `DecisionManager` records decisions (`undecided` → `kept` or `trashed`) keyed by asset `localIdentifier`
4. Decisions are persisted to `UserDefaults` as JSON-encoded `[String: PhotoDecision]`
5. Home view only shows `undecided` photos; Trash view shows `trashed` photos

### Swipe Mechanics (HomeView/PhotoCardView)

- **Left swipe** → keep (green heart indicator)
- **Right swipe** → trash (red trash indicator)
- Cards stack with scale/offset visual effect (3 visible cards)
- Undo support via `DecisionManager.decisionHistory` stack (max 50 items)
- Additional actions: favorite (marks in Photos library), move to album

### Tab Structure (MainTabView)

| Tab | View | Purpose |
|-----|------|---------|
| 정리하기 (Organize) | `HomeView` | Tinder-style card swipe |
| 라이브러리 (Library) | `LibraryView` | Category-based recommendations (today, recent, large files) |
| 휴지통 (Trash) | `TrashView` | Review/restore/permanently delete trashed photos |
| 설정 (Settings) | Placeholder | Not yet implemented |

### App Flow

`RootView` controls the flow: Onboarding → Permission Request → MainTabView. Onboarding completion is persisted via `UserDefaults("hasCompletedOnboarding")`.

### Library Tab (Recommendation Categories)

`LibraryView` shows `PhotoCategory` cards (today's photos, recent 7 days, large files). Tapping a category navigates to `CategoryDetailView` which reuses `HomeViewModel` with filtered photos via `setFilteredPhotos()`.

## Key Conventions

- All UI text is in Korean (한국어)
- `PhotoDecision` enum: `.undecided`, `.kept`, `.trashed`
- `PhotoAlbum.type` determines editability: `.userAlbum` is editable, `.smartAlbum` is read-only, `.sharedAlbum` cannot be deleted
- Image loading uses `PHCachingImageManager` with two modes: `loadThumbnail` (opportunistic) and `loadFullSizeImage` (high quality)
- Location names on cards use `MKReverseGeocodingRequest` (iOS 26 MapKit API)
- File sizes accessed via `PHAssetResource.value(forKey: "fileSize")`
