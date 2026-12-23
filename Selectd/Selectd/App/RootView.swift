import SwiftUI

struct RootView: View {
    @Environment(PermissionManager.self) private var permission
    @Environment(\.scenePhase) private var scene

    var body: some View {
        Group {
            if permission.hasPhotoAccess {
                MainTabView()
            } else {
                PermissionRequestView()
            }
        }
        .onChange(of: scene) { _, phase in
            if phase == .active { permission.refresh() }
        }
    }
}
