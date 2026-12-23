import SwiftUI

struct RecentAlbums: View {
    let model: HomeViewModel
    let photo: PhotoItem
    @Environment(PhotoLibraryService.self) private var library

    var body: some View {
        let albums = model.recentAlbumIDs.compactMap { id in
            library.albums.first { $0.id == id }
        }
        if !albums.isEmpty {
            GlassEffectContainer(spacing: 7) {
                HStack(spacing: 9) {
                    ForEach(albums) { album in
                        Button {
                            let destination = AlbumDestination(id: .existing(album.id), title: album.title,
                                                               cover: album.cover, count: album.photoCount, includedCount: 0)
                            model.addToAlbum(destination, for: photo.id)
                        } label: {
                            HStack(spacing: 6) {
                                LibraryImage(asset: album.cover, pixels: 96)
                                    .frame(width: 28, height: 28)
                                    .clipShape(.rect(cornerRadius: 7))
                                Text(verbatim: album.title)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Image(systemName: "plus").font(.caption.bold())
                            }
                            .font(.subheadline.weight(.semibold))
                            .padding(.leading, 8)
                            .padding(.trailing, 13)
                            .frame(minHeight: 44)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)
                        .glassEffect(.regular.tint(.black.opacity(0.25)).interactive(), in: Capsule())
                        .accessibilityLabel("library.add")
                        .accessibilityValue(Text(verbatim: album.title))
                    }
                }
            }
            .environment(\.colorScheme, .dark)
        }
    }
}
