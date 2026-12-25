import Photos
import SwiftUI

/// 앱 휴지통. 사진 앱의 원본은 여기서 확인한 뒤에만 지운다.
struct TrashView: View {
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(TrashManager.self) private var trash
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var preview: Shot?
    @State private var muted = true
    @Namespace private var thumbnails
    @State private var error: String?
    @State private var items: [Shot] = []
    @State private var width: CGFloat = 0

    private static let gap: CGFloat = 2
    private static let columns = 3

    private func gather() {
        items = decisions.trashed(in: photos.assets).compactMap { photos.assets[$0].map(Shot.init) }
            .sorted { ($0.date ?? .distantPast, $0.id) > ($1.date ?? .distantPast, $1.id) }
        // 고른 사진이 하나라도 사라지면 남은 사진만 지우지 않고 다시 고르게 한다.
        if !selection.isSubset(of: items.map(\.id)) { selection = [] }
        if let preview, !items.contains(where: { $0.id == preview.id }) { self.preview = nil }
        if items.isEmpty { selecting = false }
    }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView("trash.empty", systemImage: "trash")
                } else {
                    grid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background(Color.canvas)
            .navigationTitle("tab.trash")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if !items.isEmpty { toolbar } }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !selection.isEmpty { deleteButton }
            }
            .disabled(trash.isDeleting)
            .overlay { if trash.isDeleting { ProgressView() } }
            .photoError($error)
        }
        .tint(.primary)
        .fullScreenCover(item: $preview, onDismiss: { muted = true }) { shot in
            Group {
                if shot.kind == .video {
                    GeometryReader { proxy in
                        ClipStage(shot: shot, stage: proxy.size, held: false, muted: $muted)
                    }
                } else {
                    Color.black
                        .overlay { ShotImage(id: shot.id, size: .full) }
                        .onTapGesture { preview = nil }
                        .accessibilityLabel(label(shot))
                        .accessibilityAddTraits(.isImage)
                }
            }
            .background(Color.black)
            .overlay(alignment: .topTrailing) {
                Button("common.close", systemImage: "xmark") { preview = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .padding()
            }
            .accessibilityAction(.escape) { preview = nil }
            .preferredColorScheme(.dark)
            .navigationTransition(.zoom(sourceID: shot.id, in: thumbnails))
        }
        .onChange(of: decisions.revision, initial: true) { gather() }
        .onChange(of: photos.loads) { gather() }
    }

    private var grid: some View {
        let side = max(1, (width - Self.gap * CGFloat(Self.columns - 1)) / CGFloat(Self.columns))
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: Self.gap), count: Self.columns), alignment: .leading, spacing: Self.gap) {
                ForEach(items) { shot in cell(shot).frame(width: side, height: side) }
            }
            .gesture(PhotoRangeGesture(ids: items.map(\.id), pitch: side + Self.gap, rowPitch: side + Self.gap, columns: Self.columns, selection: Binding(
                get: { selection },
                set: { value in
                    guard value != selection else { return }
                    selection = value
                    if !value.isEmpty { selecting = true }
                    Haptic.check.play()
                }
            )))
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if selecting {
            ToolbarItem(placement: .topBarLeading) {
                let all = selection.count == items.count
                Button(all ? "trash.deselectAll" : "trash.selectAll") { selection = all ? [] : Set(items.map(\.id)) }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(selecting ? "common.cancel" : "common.select") {
                selecting.toggle()
                selection = []
            }
        }
    }

    private var deleteButton: some View {
        Button { delete(items.map(\.id).filter(selection.contains)) } label: {
            Text(String(format: String(localized: "trash.deleteCount"), selection.count))
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 28).frame(height: 50).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.red).interactive(), in: Capsule())
        .frame(maxWidth: .infinity)
        .frame(height: 66)
    }

    private func label(_ shot: Shot) -> String {
        shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item")
    }

    private func cell(_ shot: Shot) -> some View {
        let on = selection.contains(shot.id)
        return Button {
            if selection.remove(shot.id) == nil { selection.insert(shot.id) }
            selecting = true
            Haptic.check.play()
        } label: {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { ShotImage(id: shot.id, size: .cell, fill: true) }
                .checked(on)
                .overlay(alignment: .bottomLeading) { if shot.kind == .video { VideoLength(id: shot.id) } }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .matchedTransitionSource(id: shot.id, in: thumbnails)
        .highPriorityGesture(LongPressGesture().onEnded { _ in preview = shot })
        .accessibilityLabel(label(shot))
        .accessibilityAction(named: "photo.preview") { preview = shot }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func delete(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            do {
                // iOS가 사진 수를 보여 주며 한 번 더 확인한다. 취소하면 휴지통은 그대로다.
                try await trash.deleteFromLibrary(ids)
                selecting = false
                selection = []
                // 보관함을 다시 읽은 뒤에 기록을 지워, 지운 사진이 남은 사진으로 잠깐 되살아나지 않게 한다.
                await photos.load()
                decisions.forget(ids)
                photos.refresh()
                Haptic.drop.play()
            } catch let failure as PHPhotosError where failure.code == .userCancelled {
                return
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
