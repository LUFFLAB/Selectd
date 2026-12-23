import Photos
import SwiftUI

struct LaterView: View {
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @State private var compare: ComparisonBatch?
    @State private var clips: ReviewBatch?

    var body: some View {
        let saved = photos.assets.filter { decisions.getDecision(for: $0.localIdentifier) == .later }
        let videos = saved.filter { $0.mediaType == .video }
        let images = saved.filter { $0.mediaType == .image }
        let byID = Dictionary(uniqueKeysWithValues: images.map { ($0.localIdentifier, $0) })
        let groups = decisions.groupsForLater(among: Set(byID.keys))
        let inGroups = Set(groups.flatMap(\.ids))
        let singles = images.filter { !inGroups.contains($0.localIdentifier) }
        VStack(spacing: 0) {
            if let cover = groups.first.flatMap({ byID[$0.suggestedID] }) {
                row("sort.similar", cover: cover,
                    detail: String(format: String(localized: "sort.groupCount"), groups.count, groups.reduce(0) { $0 + $1.ids.count }),
                    symbol: "rectangle.split.2x1") {
                    compare = ComparisonBatch(groups: groups, assets: byID)
                }
            }
            if let video = videos.first {
                row("media.videos", cover: video, detail: itemCount(videos.count), symbol: "play.fill") {
                    clips = ReviewBatch(assets: videos, title: String(localized: "media.videos"))
                }
            }
            PhotoGrid(title: String(localized: "moments.later"), assets: singles, scope: .later)
                .overlay {
                    if saved.isEmpty {
                        ContentUnavailableView("moments.empty", systemImage: "clock")
                            .allowsHitTesting(false)
                    }
                }
        }
        .background(Color.canvas)
        .navigationTitle("moments.later")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $compare) { CompareView(batch: $0) }
        .fullScreenCover(item: $clips) { ClipDeckView(assets: $0.assets) }
    }

    private func row(_ title: LocalizedStringKey, cover: PHAsset, detail: String, symbol: String,
                     open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 14) {
                LibraryImage(asset: cover, pixels: 200)
                    .frame(width: 76, height: 64)
                    .clipShape(.rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
    }
}
