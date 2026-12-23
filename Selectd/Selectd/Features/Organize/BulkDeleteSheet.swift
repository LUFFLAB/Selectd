import Photos
import SwiftUI

struct BulkDeleteSheet: View {
    static let barHeight: CGFloat = 54

    let batch: ReviewBatch
    let apply: (Set<String>) -> Void
    private let centerY: CGFloat?
    private let reveal: CGFloat
    private let previewReady: Bool
    private let thumbnailState: ((String, Bool) -> Void)?
    private let resume: ((String?) -> Void)?
    private let ids: [String]
    @State private var focused: String?
    @State private var position = ScrollPosition()
    @State private var spread: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: Set<String>
    @State private var confirmingFavorites = false
    @Environment(\.dismiss) private var dismiss

    init(batch: ReviewBatch, selected: Bool, centerY: CGFloat? = nil, reveal: CGFloat = 1,
         previewReady: Bool = true,
         thumbnailState: ((String, Bool) -> Void)? = nil,
         resume: ((String?) -> Void)? = nil, apply: @escaping (Set<String>) -> Void) {
        self.batch = batch
        self.apply = apply
        self.resume = resume
        self.centerY = centerY
        self.reveal = reveal
        self.previewReady = previewReady && !selected
        self.thumbnailState = thumbnailState
        ids = batch.assets.map(\.localIdentifier)
        _selection = State(initialValue: selected ? Set(ids) : [])
    }

    var body: some View {
        Group {
            if let resume {
                VStack(spacing: 0) {
                    selectionBar { resume(nil) }
                    grid
                }
            } else {
                NavigationStack {
                    grid
                        .background(Color.canvas)
                        .navigationTitle(batch.title)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("common.cancel", systemImage: "xmark") { dismiss() }
                            }
                            ToolbarItem(placement: .primaryAction) { selectAll }
                        }
                }
            }
        }
        .confirmationDialog("compare.favoriteWarning", isPresented: $confirmingFavorites, titleVisibility: .visible) {
            Button("common.delete", role: .destructive) { apply(selection) }
            Button("common.cancel", role: .cancel) {}
        }
    }

    private func selectionBar(close: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("close", tableName: "Swipe"))
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(batch.title)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
            selectAll
                .glassEffect(.regular.interactive(), in: .capsule)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .frame(height: Self.barHeight, alignment: .top)
        .opacity(marks)
    }

    private var selectAll: some View {
        let all = selection.count == ids.count
        return Button {
            selection = all ? [] : Set(ids)
        } label: {
            Text(all ? "trash.deselectAll" : "trash.selectAll")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, resume == nil ? 0 : 16)
                .frame(minHeight: resume == nil ? nil : 44)
                .contentShape(Capsule())
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            if batch.assets.contains(where: { selection.contains($0.localIdentifier) && $0.isFavorite }) {
                confirmingFavorites = true
            } else {
                apply(selection)
            }
        } label: {
            Label(String(format: String(localized: "trash.deleteCount"), selection.count), systemImage: "trash")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 16)
                .contentTransition(.numericText())
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .foregroundStyle(.red)
        .padding(.top, 8)
        .padding(.bottom, resume == nil ? 8 : 0)
    }

    private var marks: CGFloat { min(1, max(0, (reveal - 0.76) / 0.24)) }

    private var grid: some View {
        GeometryReader { proxy in
            let viewport = proxy.size
            let layout = PhotoGridLayout(viewport: viewport, count: ids.count, centerY: centerY)
            let ordered = layout.centered(ids)
            let gap = PhotoGridLayout.gap
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: layout.columns), spacing: gap) {
                    ForEach(0..<layout.leading, id: \.self) { _ in
                        Color.clear.aspectRatio(1, contentMode: .fit).allowsHitTesting(false)
                    }
                    ForEach(layout.centered(batch.assets), id: \.localIdentifier) { asset in
                        let lifted = focused == asset.localIdentifier
                        let zoom = lifted && !reduceMotion ? spread : 0
                        cell(asset, markOpacity: lifted ? 1 - spread : marks)
                            .visualEffect { effect, tile in
                                let frame = tile.frame(in: .scrollView)
                                return effect
                                    .scaleEffect(1 + zoom * (PhotoGridLayout.expandedScale - 1))
                                    .offset(x: (viewport.width / 2 - frame.midX) * zoom,
                                            y: ((centerY ?? viewport.height / 2) - frame.midY) * zoom)
                            }
                            .opacity(lifted ? 1 : 1 - 0.66 * spread)
                            .zIndex(lifted ? 1 : 0)
                    }
                }
                .modifier(PhotoRangeSelection(ids: ordered, pitch: layout.pitch, columns: layout.columns,
                                              leading: layout.leading, selection: $selection,
                                              settled: previewReady && focused == nil))
                .gesture(PhotoPinch(direction: .outward, enabled: resume != nil) { point, progress in
                    guard let index = PhotoPinch.tile(at: point, columns: layout.columns, pitch: layout.pitch,
                                                     count: ordered.count, leading: layout.leading) else { return }
                    focused = ordered[index]
                    spread = progress
                } end: { commit in
                    if commit, let focused {
                        withAnimation(reduceMotion || spread >= 1 ? nil : .smooth(duration: 0.14)) {
                            spread = 1
                        } completion: {
                            resume?(focused)
                        }
                        return
                    }
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                        focused = nil
                        spread = 0
                    }
                })
                .padding(.top, layout.top)
                .padding(.bottom, layout.bottom)
            }
            .scrollPosition($position)
            .onAppear {
                if layout.initialOffset > 0 { position.scrollTo(y: layout.initialOffset) }
            }
            .opacity(min(1, reveal * 2.6))
            .scaleEffect(reduceMotion || focused != nil ? 1 : 1.18 - 0.18 * reveal)
            .clipped()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !selection.isEmpty {
                    deleteButton
                        .frame(maxWidth: .infinity)
                        .background(.bar)
                        .opacity(marks)
                }
            }
        }
    }

    private func cell(_ asset: PHAsset, markOpacity: CGFloat) -> some View {
        let id = asset.localIdentifier
        let selected = selection.contains(id)
        return Button {
            if !selection.insert(id).inserted { selection.remove(id) }
        } label: {
            LibraryImage(asset: asset, pixels: 400) { ready in thumbnailState?(id, ready) }
                .onAppear { thumbnailState?(id, false) }
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    if asset.isFavorite {
                        Image(systemName: "heart.fill").foregroundStyle(.white).padding(8).shadow(radius: 3)
                            .opacity(markOpacity)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    PhotoCheck(id: id, selected: selected)
                        .padding(3)
                        .opacity(markOpacity)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityActions {
            if let resume {
                Button { resume(id) } label: { Text("showPhoto", tableName: "Swipe") }
            }
        }
        .accessibilityLabel(asset.displayDate)
        .accessibilityValue(asset.isFavorite ? String(localized: "home.action.favorite") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
