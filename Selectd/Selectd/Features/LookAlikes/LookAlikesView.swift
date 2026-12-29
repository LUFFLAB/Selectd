import SwiftUI

/// 닮은 사진을 묶음마다 작게 모아 놓는다. 가로로 쓸거나 눌러서 고르고, 고르지 않은 사진은 건드리지 않는다.
struct LookAlikesView: View {
    let model: FeedModel
    let source: SceneSource
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.dismiss) private var dismiss
    @State private var list = SteadyGroups()
    @State private var selection: Set<String> = []
    /// 방금 이 화면에서 정한 시점. 그 뒤로 달라지지 않았을 때만 되돌린다.
    @State private var decided: Int?
    @State private var width: CGFloat = 0

    private static let gap: CGFloat = 2
    private static let columns = 4

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                ForEach(list.groups) { group($0.shots) }
            }
            .padding(.vertical, 8)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Color.canvas)
        .overlay {
            if list.groups.isEmpty, decided != nil {
                ContentUnavailableView("sort.finished", systemImage: "checkmark.circle")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let decided, model.decisions.revision == decided {
                UndoBar {
                    withAnimation(.snappy(duration: 0.3)) { _ = model.decisions.undo() }
                    self.decided = nil
                }
            }
        }
        .toolbar {
            if !selection.isEmpty {
                PickToolbar(isPicking: true, isAll: false, cancel: { selection = [] }, selectAll: nil, delete: { delete(Array(selection)) })
            }
        }
        .navigationBarBackButtonHidden(!selection.isEmpty)
        .toolbarVisibility(selection.isEmpty ? .automatic : .hidden, for: .tabBar)
        .navigationTitle(selection.isEmpty ? source.title : Tally(selection.count, of: list.groups.flatMap(\.shots)).selected)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.decisions.revision, initial: true) { gather() }
        .onChange(of: photos.loads) { gather() }
        .onChange(of: photos.lookAlikes) { gather() }
        .onChange(of: photos.hasSurveyed) { gather() }
    }

    /// 처음에는 많이 찍은 장면부터 보여 주고, 지우는 동안에는 자리를 바꾸지 않는다. 화면에서 사라진 사진은 고른 것에서도 뺀다.
    private func gather() {
        let found = source.groups(in: model, matches: photos.lookAlikes)
        withAnimation(list.groups.isEmpty ? nil : .snappy(duration: 0.3)) { list.update(found) }
        selection.formIntersection(found.joined().map(\.id))
        if found.isEmpty, source == .series || photos.hasSurveyed, model.decisions.revision != decided { dismiss() }
    }

    private func group(_ shots: [Shot]) -> some View {
        let ids = shots.map(\.id)
        let all = selection.isSuperset(of: ids)
        let side = max(1, (width - Self.gap * CGFloat(Self.columns - 1)) / CGFloat(Self.columns))
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(shots[0].date.map(dayTitle) ?? "").font(.subheadline.weight(.semibold))
                Text(Tally(shots).total).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button {
                    if all { selection.subtract(ids) } else { selection.formUnion(ids) }
                    Haptic.check.play()
                } label: {
                    Text(all ? "trash.deselectAll" : "trash.selectAll")
                        .font(.subheadline)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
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
            ShotImage(id: shot.id, size: .cell, fill: true, isShown: true)
                .frame(width: side, height: side)
                .checked(on)
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("common.delete", systemImage: "trash", role: .destructive) { delete([shot.id]) }
        } preview: {
            // 초점이 맞았는지 보려고 길게 누르면 크게 보여 준다.
            let rect = shot.rect(in: CGSize(width: 340, height: 520))
            ShotImage(id: shot.id, size: .full, isShown: true).frame(width: rect.width, height: rect.height).environment(photos)
        }
        .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func delete(_ ids: [String]) {
        let done = model.trash(picked: ids)
        guard !done.isEmpty else { return }
        decided = model.undoPoint(for: done)
        selection.subtract(done)
        Haptic.drop.play()
    }
}

/// 몇 장을 지워 묶음이 작아져도 보던 자리에 둔다. 없어진 묶음을 되돌리면 있던 자리로 돌아온다.
struct SteadyGroups {
    struct Group: Identifiable {
        let id: Int
        let shots: [Shot]
    }

    private(set) var groups: [Group] = []
    private var places: [String: Int] = [:]
    private var next = 0

    mutating func update(_ found: [[Shot]]) {
        var taken: Set<Int> = []
        groups = found.map { shots in
            var place = next
            if let known = shots.compactMap({ places[$0.id] }).first(where: { !taken.contains($0) }) { place = known } else { next += 1 }
            taken.insert(place)
            for shot in shots { places[shot.id] = place }
            return Group(id: place, shots: shots)
        }
        .sorted { $0.id < $1.id }
    }
}
