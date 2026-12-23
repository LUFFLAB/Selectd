import Photos
import SwiftUI

/// 앱 휴지통. 사진 앱의 원본은 여기서 확인한 뒤에만 지운다.
struct TrashView: View {
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(TrashManager.self) private var trash
    @State private var checked: Set<String> = []
    @State private var error: String?
    /// 고른 사진이 사진 앱에서 지워져 고른 것이 없어졌을 때. 다시 고르기 전에는 전부 지우는 버튼으로 바뀌지 않는다.
    @State private var isLost = false
    @State private var items: [Shot] = []

    /// 접근할 수 없게 된 사진의 기록은 남겨 두고 보여 주지만 않는다.
    private func gather() {
        items = decisions.trashedIDs.compactMap { photos.assets[$0].map(Shot.init) }
            .sorted { ($0.date ?? .distantPast, $0.id) > ($1.date ?? .distantPast, $1.id) }
        let left = checked.intersection(items.map(\.id))
        if left.isEmpty, !checked.isEmpty { isLost = true }
        checked = left
    }

    var body: some View {
        // 체크한 사진이 있으면 그 사진만, 없으면 전부 대상이다.
        let targets = checked.isEmpty ? items.map(\.id) : Array(checked)
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView("trash.empty", systemImage: "trash")
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                            ForEach(items) { shot in cell(shot) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.canvas)
            .navigationTitle("tab.trash")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        let all = checked.count == items.count
                        Button(all ? "trash.deselectAll" : "trash.selectAll") {
                            checked = all ? [] : Set(items.map(\.id))
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !items.isEmpty, !isLost { actions(targets) }
            }
            .disabled(trash.isDeleting)
            .overlay { if trash.isDeleting { ProgressView() } }
            .photoError($error)
        }
        .tint(.primary)
        .onChange(of: decisions.revision, initial: true) { gather() }
        .onChange(of: photos.loads) { gather() }
        .onChange(of: checked) { if !checked.isEmpty { isLost = false } }
    }

    private func actions(_ targets: [String]) -> some View {
        HStack(spacing: 10) {
            Button {
                // 저장하지 못했다면 고른 사진을 그대로 둔다.
                guard withAnimation(.snappy, { decisions.set(nil, for: targets) }) else { return }
                checked = []
                Haptic.undo.play()
            } label: {
                Text(checked.isEmpty ? String(localized: "trash.restoreAll") : String(format: String(localized: "trash.restoreCount"), checked.count))
                    .padding(.horizontal, 18).frame(height: 48).contentShape(Capsule())
            }
            .glassEffect(.regular.interactive(), in: Capsule())
            Button { delete(targets) } label: {
                Text(checked.isEmpty ? String(format: String(localized: "trash.deleteAll"), targets.count)
                    : String(format: String(localized: "trash.deleteCount"), targets.count))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22).frame(height: 48).contentShape(Capsule())
            }
            .glassEffect(.regular.tint(.red).interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.semibold))
        .frame(maxWidth: .infinity)
        .frame(height: 64)
    }

    private func cell(_ shot: Shot) -> some View {
        let on = checked.contains(shot.id)
        return Button {
            if checked.remove(shot.id) == nil { checked.insert(shot.id) }
            Haptic.check.play()
        } label: {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { ShotImage(id: shot.id, size: .cell, fill: true) }
                .overlay(alignment: .bottomTrailing) { if shot.kind == .video { VideoLength(id: shot.id) } }
                .checked(on)
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func delete(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            do {
                // iOS가 사진 수를 보여 주며 한 번 더 확인한다. 취소하면 휴지통은 그대로다.
                try await trash.deleteFromLibrary(ids)
                checked = []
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
