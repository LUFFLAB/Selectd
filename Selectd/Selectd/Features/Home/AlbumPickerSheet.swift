import Photos
import SwiftUI

struct AlbumPickerSheet: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private let assets: [PHAsset]
    private let onAdded: (AlbumAddition) -> Void

    @State private var destinations: [AlbumDestination]?
    @State private var selected = Set<AlbumDestination.ID>()
    @State private var showingNamePrompt = false
    @State private var albumName = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(assets: [PHAsset], onAdded: @escaping (AlbumAddition) -> Void) {
        var seen = Set<String>()
        self.assets = assets.filter { seen.insert($0.localIdentifier).inserted }
        self.onAdded = onAdded
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Text("picker.title", tableName: "AlbumPicker"))
                .navigationBarTitleDisplayMode(.inline)
                .navigationSubtitle(String(
                    localized: "picker.selected",
                    defaultValue: "\(assets.count) selected",
                    table: "AlbumPicker",
                    locale: locale
                ))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("common.cancel", role: .cancel) { dismiss() }
                            .disabled(isSaving)
                    }
                }
                .disabled(isSaving)
        }
        .interactiveDismissDisabled(isSaving)
        .presentationDetents([.medium, .large])
        .task { await loadAlbums() }
        .sensoryFeedback(.selection, trigger: selected)
        .alert(Text("picker.new", tableName: "AlbumPicker"), isPresented: $showingNamePrompt) {
            TextField(String(localized: "picker.name", table: "AlbumPicker"), text: $albumName)
            Button("common.cancel", role: .cancel) {}
            Button("common.create", action: stageNewAlbum)
                .disabled(trimmedName.isEmpty)
        }
        .alert(Text("picker.error", tableName: "AlbumPicker"), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("common.done", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let destinations {
            if destinations.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("picker.empty", tableName: "AlbumPicker")
                    } icon: {
                        Image(systemName: "rectangle.stack")
                    }
                } actions: {
                    newAlbumButton.buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    newAlbumButton
                        .font(.headline)
                        .frame(minHeight: 44)
                    ForEach(destinations) { album in
                        albumRow(album)
                    }
                }
                .listStyle(.plain)
                .safeAreaInset(edge: .bottom) { addButton }
            }
        } else {
            ProgressView()
        }
    }

    private var newAlbumButton: some View {
        Button {
            albumName = ""
            showingNamePrompt = true
        } label: {
            Label {
                Text("picker.new", tableName: "AlbumPicker")
            } icon: {
                Image(systemName: "plus")
            }
        }
    }

    private func albumRow(_ album: AlbumDestination) -> some View {
        let included = album.includedCount == assets.count
        let isSelected = selected.contains(album.id)
        return Button {
            if !selected.insert(album.id).inserted {
                selected.remove(album.id)
            }
        } label: {
            HStack(spacing: 14) {
                AlbumCover(asset: album.cover)
                    .id(album.cover?.localIdentifier)
                VStack(alignment: .leading, spacing: 3) {
                    Text(album.title)
                        .font(.body.weight(.medium))
                        .lineLimit(2)
                    Text(detail(for: album))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: isSelected || included ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(included)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func detail(for album: AlbumDestination) -> String {
        if album.isDraft {
            return String(localized: "picker.new", table: "AlbumPicker")
        }
        if album.includedCount == assets.count {
            return String(localized: "picker.included", table: "AlbumPicker")
        }
        if album.includedCount > 0 {
            return String(
                localized: "picker.partial",
                defaultValue: "\(album.includedCount) already added",
                table: "AlbumPicker",
                locale: locale
            )
        }
        return String(
            localized: "picker.count",
            defaultValue: "\(album.count) items",
            table: "AlbumPicker",
            locale: locale
        )
    }

    private var addButton: some View {
        Button(action: save) {
            Group {
                if isSaving {
                    ProgressView()
                } else if selected.isEmpty {
                    Text("picker.add", tableName: "AlbumPicker")
                } else {
                    Text(String(
                        localized: "picker.submit",
                        defaultValue: "Add to \(selected.count) albums",
                        table: "AlbumPicker",
                        locale: locale
                    ))
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(ActionButtonStyle())
        .disabled(selected.isEmpty || assets.isEmpty || isSaving)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private var trimmedName: String {
        albumName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func stageNewAlbum() {
        guard !trimmedName.isEmpty else { return }
        let draft = AlbumDestination(
            id: .draft(UUID()), title: trimmedName, cover: assets.first, count: 0, includedCount: 0
        )
        destinations?.insert(draft, at: 0)
        selected.insert(draft.id)
    }

    private func loadAlbums() async {
        do {
            let albums = try await photoService.albumDestinations(for: assets)
            let drafts = destinations?.filter(\.isDraft) ?? []
            let updated = drafts + albums
            selected.formIntersection(updated.filter { $0.includedCount < assets.count }.map(\.id))
            destinations = updated
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        guard !isSaving, let destinations, !selected.isEmpty else { return }
        isSaving = true
        let targets = destinations.filter { selected.contains($0.id) }
        Task {
            defer { isSaving = false }
            do {
                let addition = try await photoService.add(assets, to: targets)
                onAdded(addition)
                dismiss()
            } catch is CancellationError {
                return
            } catch let error as PHPhotosError where error.code == .userCancelled {
                return
            } catch {
                errorMessage = error.localizedDescription
                await loadAlbums()
            }
        }
    }
}

private struct AlbumCover: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var request: PHImageRequestID?
    let asset: PHAsset?

    var body: some View {
        Color(.secondarySystemFill)
            .frame(width: 52, height: 52)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
            .onAppear {
                guard let asset else { return }
                let size = 52 * displayScale
                request = photoService.loadCardImage(for: asset, targetSize: CGSize(width: size, height: size)) { loaded, _ in
                    if let loaded { image = loaded }
                }
            }
            .onDisappear {
                if let request { photoService.cancelImageRequest(request) }
                request = nil
            }
    }
}
