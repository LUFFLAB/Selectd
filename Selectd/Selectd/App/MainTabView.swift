import Photos
import SwiftUI

enum PhotoTab { case organize, picks, library, trash }

struct MainTabView: View {
    @State private var tab = PhotoTab.organize
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(\.scenePhase) private var scene

    var body: some View {
        let ids = decisions.trashedIDs
        let trashed = ids.isEmpty ? [] : photos.assets.filter { ids.contains($0.localIdentifier) }
        TabView(selection: $tab) {
            Tab("tab.organize", systemImage: "rectangle.portrait.on.rectangle.portrait.angled", value: .organize) {
                OrganizeView(browsing: false, tab: $tab)
            }
            Tab("moments.picks", systemImage: "square.grid.2x2", value: .picks) {
                OrganizeView(browsing: true, tab: $tab)
            }
            Tab("tab.library", systemImage: "photo.on.rectangle.angled", value: .library) {
                LibraryView()
            }
            Tab("tab.trash", systemImage: "trash", value: .trash) {
                TrashView(items: trashed)
            }
            .badge(trashed.count)
        }
        .id(photos.accessRevision)
        .onAppear { PHPhotoLibrary.shared().register(photos) }
        .onDisappear { PHPhotoLibrary.shared().unregisterChangeObserver(photos) }
        .onChange(of: scene) { _, phase in
            if phase == .active { photos.refresh() }
        }
        .task(id: photos.revision) {
            await photos.fetchPhotos()
            await photos.fetchAlbums()
        }
    }
}
