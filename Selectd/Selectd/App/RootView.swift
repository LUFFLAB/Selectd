import SwiftUI

struct RootView: View {
    @Environment(PermissionManager.self) private var permission
    @Environment(DecisionManager.self) private var decisions
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.scenePhase) private var scene
    @AppStorage("appearance") private var appearance = AppAppearance.system

    var body: some View {
        Group {
            if permission.hasPhotoAccess {
                MainView(decisions: decisions, seen: photos.seen)
            } else {
                PermissionRequestView().preferredColorScheme(appearance.scheme)
            }
        }
        .onChange(of: scene) { _, phase in
            if phase == .active { permission.refresh() }
        }
    }
}
