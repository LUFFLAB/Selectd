import Photos
import SwiftUI

struct MultiplePicks: View {
    @State private var group: Comparison
    let assets: [String: PHAsset]
    let finish: ([String: PhotoDecision]) -> Void
    @Environment(\.dismiss) private var dismiss

    init(group: Comparison, assets: [String: PHAsset], finish: @escaping ([String: PhotoDecision]) -> Void) {
        _group = State(initialValue: group)
        self.assets = assets
        self.finish = finish
    }

    private var title: String {
        let kept = group.kept.count
        if kept == 0 { return String(localized: "compare.pick") }
        if kept == group.ids.count { return String(format: String(localized: "compare.all"), kept) }
        return String(format: String(localized: "compare.apply"), kept, group.ids.count - kept)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [.init(.adaptive(minimum: 140), spacing: 9)], spacing: 9) {
                    ForEach(group.ids, id: \.self) { id in
                        if let asset = assets[id] {
                            tile(asset, kept: group.kept.contains(id))
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.canvas)
            .navigationTitle("compare.pick")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(group.kept.count == group.ids.count ? "trash.deselectAll" : "trash.selectAll") {
                        group.selectAll(group.kept.count != group.ids.count)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { finish(group.decisions) } label: {
                    Text(title).frame(maxWidth: .infinity)
                }
                .buttonStyle(ActionButtonStyle())
                .disabled(group.kept.isEmpty)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(Color.canvas)
            }
        }
    }

    private func tile(_ asset: PHAsset, kept: Bool) -> some View {
        Button {
            group.toggle(asset.localIdentifier)
        } label: {
            LibraryImage(asset: asset, pixels: 640)
                .aspectRatio(1, contentMode: .fit)
                .overlay { if !kept { Color.black.opacity(0.28) } }
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: kept ? "checkmark" : "trash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(kept ? Color.accentColor : Color.primary)
                        .frame(width: 34, height: 34)
                        .background(kept ? Color.seafoam : Color.canvas, in: Circle())
                        .padding(10)
                }
                .overlay(alignment: .topLeading) {
                    if asset.isFavorite {
                        Image(systemName: "heart.fill").foregroundStyle(.white).shadow(radius: 3).padding(10)
                    }
                }
                .clipShape(.rect(cornerRadius: 16))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(asset.displayDate)
        .accessibilityValue(kept ? Text("library.keep") : Text("common.delete"))
        .accessibilityAddTraits(kept ? .isSelected : [])
    }
}
