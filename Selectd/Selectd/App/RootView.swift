import SwiftUI

struct RootView: View {
    @Environment(PermissionManager.self) private var permission
    @Environment(DecisionManager.self) private var decisions
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.scenePhase) private var scene

    var body: some View {
        Group {
            if permission.hasPhotoAccess {
                MainView(decisions: decisions, seen: photos.seen)
            } else {
                PermissionRequestView()
            }
        }
        .onChange(of: scene) { _, phase in
            if phase == .active { permission.refresh() }
        }
    }
}
