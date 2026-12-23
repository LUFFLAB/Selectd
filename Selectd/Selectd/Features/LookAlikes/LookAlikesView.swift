import SwiftUI

/// 닮은 사진을 묶음마다 작게 모아 놓는다. 가로로 쓸거나 눌러서 고르고, 고르지 않은 사진은 건드리지 않는다.
struct LookAlikesView: View {
    let model: FeedModel
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [[Shot]] = []
    @State private var selection: Set<String> = []
    /// 방금 이 화면에서 정한 시점. 그 뒤로 달라지지 않았을 때만 되돌린다.
    @State private var decided: Int?
    @State private var width: CGFloat = 0

    private static let gap: CGFloat = 2
    private static let columns = 4

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                ForEach(groups, id: \.[0].id) { shots in group(shots) }
            }
            .padding(.vertical, 8)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Color.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PickActions(isPicking: !selection.isEmpty, undo: decided.flatMap { decided in
                model.decisions.revision != decided ? nil : {
                    withAnimation(.snappy(duration: 0.3)) { _ = model.decisions.undo() }
                    self.decided = nil
                }
            }, decide: { decide($0, Array(selection)) })
        }
        .navigationTitle(selection.isEmpty ? String(localized: "home.lookAlikes") : String(format: String(localized: "grid.selected"), selection.count))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.decisions.revision, initial: true) { gather() }
        .onChange(of: photos.loads) { gather() }
        .onChange(of: photos.lookAlikes) { gather() }
        .onChange(of: photos.hasSurveyed) { gather() }
    }

    /// 많이 찍은 장면부터 보여 준다. 화면에서 사라진 사진은 고른 것에서도 뺀다.
    private func gather() {
        let found = HomePicks.pending(photos.lookAlikes, model: model, index: model.index)
        withAnimation(groups.isEmpty ? nil : .snappy(duration: 0.3)) { groups = found }
        selection.formIntersection(found.joined().map(\.id))
        if found.isEmpty, photos.hasSurveyed, model.decisions.revision != decided { dismiss() }
    }

    private func group(_ shots: [Shot]) -> some View {
        let ids = shots.map(\.id)
        let all = selection.isSuperset(of: ids)
        let side = max(1, (width - Self.gap * CGFloat(Self.columns - 1)) / CGFloat(Self.columns))
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(shots[0].date.map(dayTitle) ?? "").font(.subheadline.weight(.semibold))
                Text(photoCount(shots.count)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button(all ? "trash.deselectAll" : "trash.selectAll") {
                    if all { selection.subtract(ids) } else { selection.formUnion(ids) }
                    Haptic.check.play()
                }
                .font(.subheadline)
                .frame(minHeight: 40)
            }
            .padding(.horizontal, 14)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: Self.gap), count: Self.columns), alignment: .leading, spacing: Self.gap) {
                ForEach(shots) { shot in cell(shot, side: side) }
            }
            .gesture(PhotoRangeGesture(ids: ids, pitch: side + Self.gap, rowPitch: side + Self.gap, columns: Self.columns, selection: Binding(
                get: { selection.intersection(ids) },
                set: { value in
                    let next = selection.subtracting(ids).union(value)
                    guard next != selection else { return }
                    selection = next
                    Haptic.check.play()
                }
            )))
        }
    }

    private func cell(_ shot: Shot, side: CGFloat) -> some View {
        let on = selection.contains(shot.id)
        return Button {
            if selection.remove(shot.id) == nil { selection.insert(shot.id) }
            Haptic.check.play()
        } label: {
            ShotImage(id: shot.id, size: .cell, fill: true)
                .frame(width: side, height: side)
                .checked(on)
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("library.keep", systemImage: "checkmark") { decide(.kept, [shot.id]) }
            Button("common.delete", systemImage: "trash", role: .destructive) { decide(.trashed, [shot.id]) }
        } preview: {
            // 초점이 맞았는지 보려고 길게 누르면 크게 보여 준다.
            let rect = shot.rect(in: CGSize(width: 340, height: 520))
            ShotImage(id: shot.id, size: .full).frame(width: rect.width, height: rect.height).environment(photos)
        }
        .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func decide(_ decision: PhotoDecision, _ ids: [String]) {
        // 아직 받지 못해 보이지 않는 사진은 버리지 않는다.
        let ids = ids.filter { decision == .kept || photos.seen.contains($0) }
        guard !ids.isEmpty, model.decide(ids, decision) else { return }
        decided = model.decisions.revision
        selection.subtract(ids)
        (decision == .trashed ? Haptic.drop : .check).play()
    }
}
