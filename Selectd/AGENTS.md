# Repository Guidelines

## Project Structure & Module Organization
`Selectd` is a single-target iOS app (`Selectd.xcodeproj`) built with SwiftUI.

- `Selectd/App`: app entry and navigation shell (`SelectdApp.swift`, `RootView.swift`, `MainTabView.swift`)
- `Selectd/Core/Models`: domain models such as `PhotoItem`, `PhotoAlbum`, `PhotoDecision`
- `Selectd/Core/Services`: Photos/permission/business services (e.g., `PhotoLibraryService`, `DecisionManager`)
- `Selectd/Features`: feature modules (`Home`, `Trash`, `Onboarding`, `Permission`)
- `Selectd/Resources/Assets.xcassets`: app icons and image assets

Keep new code inside the existing feature-first layout, and colocate view + view model in the same feature folder.

## Build, Test, and Development Commands
- `open Selectd.xcodeproj`: open project in Xcode
- `xcodebuild -project Selectd.xcodeproj -scheme Selectd -sdk iphonesimulator build`: CI-style simulator build
- `xcodebuild -project Selectd.xcodeproj -scheme Selectd -sdk iphonesimulator clean build`: rebuild from clean state

This app depends on Photos permissions, so runtime verification should be done in Simulator or device with photo library access.

## Coding Style & Naming Conventions
- Language: Swift 5, SwiftUI, MVVM with `@Observable` + `@MainActor` view models/services
- Indentation: 4 spaces; keep files and functions focused
- Types: `UpperCamelCase` (`HomeViewModel`), methods/properties: `lowerCamelCase`
- View names end with `View`; view models end with `ViewModel`; managers/services use `Manager`/`Service`
- Prefer Korean UI copy to match current product text

No formatter/linter config is committed yet. Match surrounding style when editing.

## Testing Guidelines
No `Tests`/`UITests` target is currently checked in. Add XCTest targets for new logic-heavy features.

- Suggested test naming: `FeatureNameTests.swift`, methods like `test_whenCondition_expectedResult()`
- Run tests (after target creation): `xcodebuild test -project Selectd.xcodeproj -scheme Selectd -destination 'platform=iOS Simulator,name=iPhone 16'`

## Commit & Pull Request Guidelines
Git history follows typed prefixes: `feat:`, `fix:`, `style:`, `chore:`, `remove:` (messages are often Korean). Keep commits small and focused.

For PRs, include:
- concise summary of behavior change
- linked issue/task ID
- screenshots or screen recording for UI changes
- test notes (what was verified in simulator/device)
