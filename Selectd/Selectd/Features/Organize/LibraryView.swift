import Photos
import SwiftUI

struct LibraryView: View {
    @Environment(PhotoLibraryService.self) private var photos
    @State private var category = Category.all
    @State private var deleting: PhotoAlbum?
    @State private var errorMessage: String?

    private enum Category { case all, videos, kept, albums }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("tab.library", selection: $category) {
                    Text("album.allPhotos").tag(Category.all)
                    Text("media.videos").tag(Category.videos)
                    Text("library.kept").tag(Category.kept)
                    Text("library.albums").tag(Category.albums)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                switch category {
                case .all:
                    PhotoGrid(title: String(localized: "album.allPhotos"), assets: photos.assets, scope: .all)
                case .videos:
                    PhotoGrid(title: String(localized: "media.videos"), assets: photos.assets.filter { $0.mediaType == .video }, scope: .videos)
                case .kept:
                    PhotoGrid(title: String(localized: "library.kept"), assets: photos.assets, scope: .kept)
                case .albums:
                    albums
                }
            }
            .background(Color.canvas)
            .navigationTitle("tab.library")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var albums: some View {
        List(photos.albums) { album in
            NavigationLink {
                AlbumPhotos(album: album)
            } label: {
                HStack(spacing: 14) {
                    LibraryImage(asset: album.cover)
                        .frame(width: 62, height: 62)
                        .clipShape(.rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(album.title).font(.headline)
                        Text(itemCount(album.photoCount)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .listRowBackground(Color.canvas)
            .swipeActions(allowsFullSwipe: false) {
                if album.canDelete {
                    Button("common.delete", role: .destructive) { deleting = album }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if photos.albums.isEmpty {
                ContentUnavailableView("library.noAlbums", systemImage: "rectangle.stack")
            }
        }
        .alert("home.moveSheet.deleteAlbum", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { album in
            Button("common.cancel", role: .cancel) {}
            Button("common.delete", role: .destructive) {
                Task {
                    do { try await photos.deleteAlbum(album) }
                    catch { errorMessage = error.localizedDescription }
                }
            }
        } message: { album in
            Text(String(format: String(localized: "home.moveSheet.deleteAlbumMessage"), album.title))
        }
        .photoError($errorMessage)
    }
}

private struct AlbumPhotos: View {
    @Environment(PhotoLibraryService.self) private var photos
    let album: PhotoAlbum
    @State private var assets: [PHAsset]?

    var body: some View {
        Group {
            if let assets {
                PhotoGrid(title: album.title, assets: assets, scope: .album)
            } else {
                ProgressView()
            }
        }
        .task(id: photos.revision) {
            let result = await PhotoLibraryService.media(in: album)
            if !Task.isCancelled { assets = result }
        }
    }
}

struct PhotoGrid: View {
    enum Scope { case remaining, all, videos, kept, album, later }
    let title: String
    let assets: [PHAsset]
    var scope: Scope = .remaining
    @Environment(DecisionManager.self) private var decisions
    @Environment(PhotoLibraryService.self) private var photos
    @State private var selection: Set<String> = []
    @State private var selecting = false
    @State private var destination: LibraryDestination?
    @State private var filing: ReviewBatch?
    @State private var lastEdit: Edit?
    @State private var undoing = false
    @State private var error: String?

    private struct Edit {
        let message: String
        let previous: [String: PhotoDecision]
        let revision: Int
        let addition: AlbumAddition?
    }

    var body: some View {
        let visible = assets.filter { asset in
            let decision = decisions.getDecision(for: asset.localIdentifier)
            switch scope {
            case .remaining: return decision == .undecided
            case .kept: return decision == .kept
            case .later: return decision == .later
            case .all, .album, .videos: return decision != .trashed
            }
        }
        VStack(spacing: 0) {
            if !visible.isEmpty {
                SelectablePhotoGrid(assets: visible, selecting: selecting, selection: $selection) { asset in
                    cell(asset, in: visible)
                }
            } else if scope == .later {
                Color.clear
            } else {
                ContentUnavailableView(scope == .kept ? "library.noKept" : "home.empty.noPhotos", systemImage: "photo.on.rectangle")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas)
        .safeAreaInset(edge: .bottom) {
            if selecting {
                let chosen = visible.filter { selection.contains($0.localIdentifier) }
                actions(chosen) { filing = ReviewBatch(assets: chosen, title: title) }
            } else if let lastEdit, lastEdit.revision == decisions.revision {
                HStack {
                    Text(lastEdit.message).font(.subheadline)
                    Spacer()
                    Button { undo(lastEdit) } label: {
                        Text("home.action.undo")
                            .font(.subheadline.bold())
                            .frame(minWidth: 72, minHeight: 46)
                            .contentShape(Rectangle())
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 9)
                .padding(.vertical, 4)
                .glassEffect(in: .capsule)
                .padding(.horizontal, 14)
            }
        }
        .disabled(undoing)
        .navigationTitle(scope == .remaining || scope == .album || scope == .later ? title : String(localized: "tab.library"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { controls(visible) }
        .toolbar(selecting ? .hidden : .visible, for: .tabBar)
        .fullScreenCover(item: $destination) { route in
            switch route {
            case .photos(let session):
                HomeView(session: session)
            case .videos(let batch):
                ClipDeckView(assets: batch.assets)
            case .preview(let photo):
                FullScreenPhotoViewer(photoItem: photo, suspended: filing != nil) {
                    actions([photo.asset]) {
                        filing = ReviewBatch(assets: [photo.asset], title: title)
                    }
                }
                .sheet(item: $filing) { albumPicker($0) }
            }
        }
        .sheet(item: Binding(
            get: { destination == nil ? filing : nil },
            set: { if destination == nil { filing = $0 } }
        )) { albumPicker($0) }
        .onChange(of: visible) { _, updated in
            selection.formIntersection(updated.map(\.localIdentifier))
            if updated.isEmpty { selecting = false }
        }
        .photoError($error)
    }

    private func albumPicker(_ batch: ReviewBatch) -> some View {
        AlbumPickerSheet(assets: batch.assets) { addition in
            filing = nil
            apply(.kept, to: batch.assets, addition: addition)
        }
    }

    @ToolbarContentBuilder
    private func controls(_ visible: [PHAsset]) -> some ToolbarContent {
        if selecting {
            ToolbarItem(placement: .topBarLeading) {
                let allSelected = selection.count == visible.count
                Button(allSelected ? "trash.deselectAll" : "trash.selectAll") {
                    selection = allSelected ? [] : Set(visible.map(\.localIdentifier))
                }
            }
            ToolbarItem(placement: .principal) {
                Text(String(format: String(localized: "trash.selectedCount"), selection.count))
                    .font(.subheadline.bold())
                    .contentTransition(.numericText())
            }
        }
        if !visible.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selecting ? "common.cancel" : "common.select") {
                    selection.removeAll()
                    selecting.toggle()
                }
                .foregroundStyle(.tint)
            }
        }
    }

    private func cell(_ asset: PHAsset, in visible: [PHAsset]) -> some View {
        let id = asset.localIdentifier
        let selected = selection.contains(id)
        return Button {
            if selecting {
                if !selection.insert(id).inserted { selection.remove(id) }
            } else {
                destination = LibraryDestination(opening: asset, in: visible, scope: scope,
                                                 decisions: decisions.decisions, title: title)
            }
        } label: {
            LibraryImage(asset: asset, pixels: 440)
                .aspectRatio(1, contentMode: .fit)
                .videoBadge(for: asset)
                .overlay(alignment: .bottomTrailing) {
                    if selecting { PhotoCheck(id: id, selected: selected) }
                }
                .overlay(alignment: .bottomLeading) {
                    if asset.isFavorite {
                        Image(systemName: "heart.fill").foregroundStyle(.white).padding(6).shadow(radius: 3)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !selecting {
                let video = asset.mediaType == .video
                Button(video ? "media.play" : "welcome.access", systemImage: video ? "play" : "magnifyingglass") {
                    destination = .preview(PhotoItem(asset: asset))
                }
                Button("library.add", systemImage: "folder.badge.plus") {
                    filing = ReviewBatch(assets: [asset], title: title)
                }
            }
        }
        .accessibilityLabel(asset.displayDate)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func actions(_ assets: [PHAsset], file: @escaping () -> Void) -> some View {
        HStack {
            if scope != .kept {
                Button { apply(.kept, to: assets) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "checkmark").font(.title3)
                        Text("library.keep").font(.caption2.weight(.medium))
                    }
                    .frame(minWidth: 54, minHeight: 48)
                }
                .accessibilityLabel("library.keep")
            }
            Button(action: file) {
                Label("library.add", systemImage: "folder.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(ActionButtonStyle())
            Button(role: .destructive) { apply(.trashed, to: assets) } label: {
                VStack(spacing: 3) {
                    Image(systemName: "trash").font(.title3)
                    Text("common.delete").font(.caption2.weight(.medium))
                }
                .frame(minWidth: 54, minHeight: 48)
            }
            .accessibilityLabel("common.delete")
        }
        .disabled(assets.isEmpty)
        .padding(12)
        .glassEffect(in: .rect(cornerRadius: 30))
        .padding(.horizontal, 12)
    }

    private func apply(_ value: PhotoDecision, to assets: [PHAsset], addition: AlbumAddition? = nil) {
        let updates = Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, value) })
        let message: String
        if let addition {
            message = String(format: String(localized: "library.added"), addition.albumCount)
        } else {
            let format = value == .kept ? String(localized: "library.saved") : String(localized: "library.trashed")
            message = String(format: format, assets.count)
        }
        let previous = decisions.apply(updates)
        lastEdit = Edit(message: message, previous: previous, revision: decisions.revision, addition: addition)
        selection.removeAll()
        selecting = false
        destination = nil
    }

    private func undo(_ edit: Edit) {
        guard edit.revision == decisions.revision else { return }
        undoing = true
        Task {
            defer { undoing = false }
            do {
                if let addition = edit.addition { try await photos.undo(addition) }
                decisions.restore(edit.previous, ifCurrent: edit.revision)
                lastEdit = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

extension View {
    func photoError(_ message: Binding<String?>) -> some View {
        alert("library.error", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("common.done", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
