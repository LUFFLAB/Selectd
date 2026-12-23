import Photos
import SwiftUI

/// 앱 휴지통. 사진 앱의 원본은 여기서 확인한 뒤에만 지운다.
struct TrashView: View {
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(TrashManager.self) private var trash
    @Environment(\.dismiss) private var dismiss
    @State private var spared: Set<String> = []
    @State private var error: String?

    @State private var items: [Shot] = []

    /// 접근할 수 없게 된 사진의 기록은 남겨 두고 보여 주지만 않는다.
    private func gather() {
        items = decisions.trashedIDs.compactMap { photos.assets[$0].map(Shot.init) }
            .sorted { ($0.date ?? .distantPast, $0.id) > ($1.date ?? .distantPast, $1.id) }
        spared.formIntersection(items.map(\.id))
    }

    var body: some View {
        let targets = items.map(\.id).filter { !spared.contains($0) }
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
                ToolbarItem(placement: .topBarLeading) {
                    Button("common.close", systemImage: "xmark") { dismiss() }
                }
                if !items.isEmpty {
                    ToolbarItem(placement: .bottomBar) {
                        // 동그라미 친 사진이 있으면 그 사진만, 없으면 전부 되돌린다.
                        Button(spared.isEmpty ? String(localized: "trash.restoreAll")
                            : String(format: String(localized: "trash.restoreCount"), spared.count)) {
                            let chosen = spared.isEmpty ? items.map(\.id) : Array(spared)
                            // 저장하지 못했다면 살리려던 동그라미를 지우지 않는다.
                            guard withAnimation(.snappy, { decisions.set(nil, for: chosen) }) else { return }
                            spared = []
                            Haptic.undo.play()
                        }
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button { delete(targets) } label: {
                            Text(String(format: String(localized: "trash.deleteCount"), targets.count))
                                .font(.headline).foregroundStyle(Color.cut)
                        }
                        .disabled(targets.isEmpty)
                    }
                }
            }
            .disabled(trash.isDeleting)
            .overlay { if trash.isDeleting { ProgressView() } }
            .photoError($error)
        }
        .tint(.primary)
        .onChange(of: decisions.revision, initial: true) { gather() }
        .onChange(of: photos.loads) { gather() }
    }

    private func cell(_ shot: Shot) -> some View {
        let safe = spared.contains(shot.id)
        return Button {
            if spared.remove(shot.id) == nil { spared.insert(shot.id) }
            Haptic.circle.play()
        } label: {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { ShotImage(id: shot.id, size: .cell, fill: true).opacity(spared.isEmpty || safe ? 1 : 0.5) }
                .overlay(alignment: .bottomTrailing) { if shot.kind == .video { VideoLength(id: shot.id) } }
                .overlay {
                    if safe { GreaseMark(kind: .circle, seed: shot.id.greaseSeed) }
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item"))
        .accessibilityAddTraits(safe ? .isSelected : [])
    }

    private func delete(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            do {
                // iOS가 사진 수를 보여 주며 한 번 더 확인한다. 취소하면 휴지통은 그대로다.
                try await trash.deleteFromLibrary(ids)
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
