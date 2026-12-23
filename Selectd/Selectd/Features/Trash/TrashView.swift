import Photos
import SwiftUI

struct TrashView: View {
    let items: [PHAsset]
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(TrashManager.self) private var trash
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var preview: PhotoItem?
    @State private var confirming = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView("trash.empty", systemImage: "trash")
                } else {
                    SelectablePhotoGrid(assets: items, selecting: selecting, selection: $selection) { asset in
                        let id = asset.localIdentifier
                        Button {
                            if selecting {
                                if !selection.insert(id).inserted { selection.remove(id) }
                            } else {
                                preview = PhotoItem(asset: asset)
                            }
                        } label: {
                            LibraryImage(asset: asset, pixels: 440)
                                .aspectRatio(1, contentMode: .fit)
                                .videoBadge(for: asset)
                                .overlay(alignment: .bottomTrailing) {
                                    if selecting { PhotoCheck(id: id, selected: selection.contains(id)) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(asset.displayDate)
                        .accessibilityAddTraits(selection.contains(id) ? .isSelected : [])
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.canvas)
            .navigationTitle("tab.trash")
            .toolbar {
                if !items.isEmpty {
                    if selecting {
                        ToolbarItem(placement: .topBarLeading) {
                            let all = selection.count == items.count
                            Button(all ? "trash.deselectAll" : "trash.selectAll") {
                                selection = all ? [] : Set(items.map(\.localIdentifier))
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(selecting ? "common.cancel" : "common.select") {
                            selecting.toggle()
                            selection.removeAll()
                        }
                    }
                }
            }
            .toolbar(selecting ? .hidden : .visible, for: .tabBar)
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    HStack {
                        Button("trash.restore", systemImage: "arrow.uturn.backward") {
                            decisions.batchRestore(assetIDs: Array(selection))
                            finish()
                        }
                        Spacer()
                        Text(String(format: String(localized: "trash.selectedCount"), selection.count))
                            .font(.subheadline)
                        Spacer()
                        Button("common.delete", systemImage: "trash", role: .destructive) { confirming = true }
                    }
                    .disabled(selection.isEmpty)
                    .padding(18)
                    .glassEffect(in: .capsule)
                    .padding(.horizontal, 12)
                }
            }
            .disabled(trash.isDeleting)
            .overlay { if trash.isDeleting { ProgressView() } }
            .onChange(of: items) { _, updated in
                selection.formIntersection(updated.map(\.localIdentifier))
                if updated.isEmpty { finish() }
            }
            .fullScreenCover(item: $preview) { photo in
                FullScreenPhotoViewer(photoItem: photo) {
                    Button("trash.restore", systemImage: "arrow.uturn.backward") {
                        decisions.batchRestore(assetIDs: [photo.id])
                        preview = nil
                    }
                    .buttonStyle(ActionButtonStyle())
                    .padding(.vertical, 12)
                }
            }
            .confirmationDialog("trash.confirm", isPresented: $confirming, titleVisibility: .visible) {
                Button(String(format: String(localized: "trash.deleteCount"), selection.count), role: .destructive) {
                    let targets = items.filter { selection.contains($0.localIdentifier) }
                    guard !targets.isEmpty else { return }
                    Task {
                        do {
                            try await trash.deleteFromLibrary(targets)
                            decisions.batchRestore(assetIDs: targets.map(\.localIdentifier))
                            finish()
                            photos.refresh()
                        } catch let failure as PHPhotosError where failure.code == .userCancelled {
                            return
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
                Button("common.cancel", role: .cancel) {}
            }
            .photoError($error)
        }
    }

    private func finish() {
        selection.removeAll()
        selecting = false
    }
}

struct FullScreenPhotoViewer<Actions: View>: View {
    @Environment(\.dismiss) private var dismiss
    let photoItem: PhotoItem
    var suspended = false
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        NavigationStack {
            Group {
                if photoItem.asset.mediaType == .video {
                    ClipPlayerView(asset: photoItem.asset, suspended: suspended)
                } else {
                    ZoomablePhoto(asset: photoItem.asset)
                }
            }
                .safeAreaInset(edge: .bottom) { actions() }
                .background(Color.canvas.ignoresSafeArea())
                .navigationBarTitleDisplayMode(.inline)
                .navigationTitle(photoItem.asset.displayDate)
                .toolbar {
                    Button("common.done", systemImage: "xmark") { dismiss() }
                }
        }
    }
}
