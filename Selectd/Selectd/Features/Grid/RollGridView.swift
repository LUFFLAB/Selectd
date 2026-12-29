import Photos
import SwiftUI

/// 보던 날의 모든 사진, 또는 이어 찍은 사진만. 가로로 쓸거나 골라서 한꺼번에 정한다.
struct RollGridView: View {
    let model: FeedModel
    let roll: Roll
    /// 이어 찍은 사진만 펼칠 때
    let burst: FeedModel.Burst?
    let focus: String?
    let hidden: String?
    let onLand: (CGRect) -> Void
    let open: (String, CGRect) -> Void
    /// 다 정하면 나간다.
    let leave: () -> Void
    /// 홈에서 연 격자는 돌아가기 버튼이 따로 있어 받지 않는다.
    let close: (() -> Void)?

    @State private var selecting: Bool
    @State private var selection: Set<String> = []
    /// 방금 이 격자에서 한꺼번에 정한 시점. 그 뒤로 달라지지 않았을 때만 되돌린다.
    @State private var decided: Int?
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(PlaceNames.self) private var names

    private static let gap: CGFloat = 2

    init(model: FeedModel, roll: Roll, burst: FeedModel.Burst?, focus: String?, hidden: String?,
         onLand: @escaping (CGRect) -> Void, open: @escaping (String, CGRect) -> Void,
         leave: @escaping () -> Void, close: (() -> Void)?) {
        self.model = model
        self.roll = roll
        self.burst = burst
        self.focus = focus
        self.hidden = hidden
        self.onLand = onLand
        self.open = open
        self.leave = leave
        self.close = close
        _selecting = State(initialValue: burst != nil)
    }

    /// 이어 찍은 사진과 홈에서 고른 묶음은 정한 만큼 화면에서 빠진다.
    private var shots: [Shot] { burst?.shots.filter { model.isPending($0) && model.index.shot($0.id) != nil } ?? (roll.isDay ? model.shots(in: roll) : roll.shots.filter(model.isPending)) }

    var body: some View {
        let shots = shots
        GeometryReader { proxy in
            let grid = measure(shots, in: proxy.size)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(grid.cell.width), spacing: Self.gap), count: grid.columns),
                              spacing: Self.gap) {
                        ForEach(shots) { shot in
                            GridCell(shot: shot, aspect: grid.cell.width / grid.cell.height, selected: selection.contains(shot.id),
                                     bytes: roll.isVideoCollection ? photos.sizes[shot.id] : nil,
                                     onLand: shot.id == focus ? onLand : nil) { rect in
                                if selecting {
                                    toggle(shot.id)
                                } else {
                                    open(shot.id, rect)
                                }
                            }
                            .opacity(shot.id == hidden ? 0 : 1)
                            .id(shot.id)
                        }
                    }
                    .gesture(PhotoRangeGesture(ids: shots.map(\.id), pitch: grid.cell.width + Self.gap,
                                               rowPitch: grid.cell.height + Self.gap, columns: grid.columns, selection: Binding(
                        get: { selection },
                        set: { value in
                            guard value != selection else { return }
                            selection = value
                            if !value.isEmpty { selecting = true }
                            Haptic.check.play()
                        }
                    )))
                    .frame(width: CGFloat(grid.columns) * (grid.cell.width + Self.gap) - Self.gap)
                    .frame(maxWidth: .infinity, minHeight: burst == nil ? nil : proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollEdgeEffectHidden(true, for: .bottom)
                .onAppear { if burst == nil, let focus { reader.scrollTo(focus, anchor: .center) } }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { undoBar }
        .background(Color.canvas)
        .navigationBarBackButtonHidden(selecting)
        .navigationTitle(selection.isEmpty ? rollTitle(roll, in: model.index, names: names) : Tally(selection.count, of: shots).selected)
        .navigationSubtitle(selectedSize)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(shots) }
        .toolbarVisibility(selecting ? .hidden : .automatic, for: .tabBar)
        .tint(.primary)
        .onChange(of: shots) { _, left in
            selection.formIntersection(left.map(\.id))
            guard left.isEmpty else { return }
            leave()
        }
    }

    private var selectedSize: String {
        guard roll.isVideoCollection, let bytes = Roll.totalBytes(for: selection, sizes: photos.sizes) else { return "" }
        return bytes.formatted(.byteCount(style: .file))
    }

    /// 이어 찍은 사진은 자르지 않고 스크롤 없이 한 화면에 놓는다.
    private func measure(_ shots: [Shot], in size: CGSize) -> (cell: CGSize, columns: Int) {
        if burst != nil {
            let layout = SheetLayout(count: shots.count, aspect: SheetLayout.aspect(of: shots), in: size, gap: Self.gap)
            if layout.cell.width > 0 { return (layout.cell, layout.columns) }
        }
        let columns = roll.isVideoCollection ? (roll.shots.count <= 12 ? 2 : 3) : (shots.count > 60 ? 4 : 3)
        let side = max(1, (size.width - Self.gap * CGFloat(columns - 1)) / CGFloat(columns))
        return (CGSize(width: side, height: roll.isVideoCollection ? side * 1.2 : side), columns)
    }

    @ToolbarContentBuilder
    private func toolbar(_ shots: [Shot]) -> some ToolbarContent {
        if selecting {
            let all = selection.count == shots.count
            PickToolbar(isPicking: !selection.isEmpty, isAll: all, cancel: burst == nil ? finish : close ?? leave,
                        selectAll: { selection = all ? [] : Set(shots.map(\.id)) }, delete: delete)
        } else {
            if let close {
                ToolbarItem(placement: .topBarLeading) { Button("common.close", systemImage: "xmark", action: close) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("common.select") { selecting = true }
            }
        }
    }

    @ViewBuilder
    private var undoBar: some View {
        if let decided, model.decisions.revision == decided {
            UndoBar {
                // 홈에서 바로 연 격자에서는 하던 자리를 옮기지 않는다.
                withAnimation(.snappy(duration: 0.3)) { _ = roll.id == model.rollID ? model.undo() : model.decisions.undo() }
                self.decided = nil
            }
        }
    }

    private func toggle(_ id: String) {
        if selection.remove(id) == nil { selection.insert(id) }
        Haptic.check.play()
    }

    private func delete() {
        let before = model.decisions.revision
        let done = withAnimation(.snappy(duration: 0.3)) { model.trash(picked: shots.map(\.id).filter(selection.contains)) }
        guard !done.isEmpty else { return }
        decided = model.decisions.revision == before ? nil : model.undoPoint(for: done)
        Haptic.drop.play()
        // 빈칸으로 보여 버리지 못한 사진은 고른 채로 남긴다.
        selection.subtract(done)
        if selection.isEmpty { finish() }
    }

    private func finish() {
        selecting = burst != nil
        selection = []
    }
}

/// 여러 장을 고르는 동안의 위쪽 버튼. 왼쪽에서 그만두고, 고른 사진이 있을 때만 오른쪽 끝에 지우기가 나온다.
/// 아래 메뉴의 휴지통과 헷갈리지 않게, 이 버튼을 쓰는 화면은 고르는 동안 아래 메뉴를 숨긴다.
struct PickToolbar: ToolbarContent {
    let isPicking: Bool
    let isAll: Bool
    let cancel: () -> Void
    /// 묶음마다 전체 선택이 따로 있으면 nil
    let selectAll: (() -> Void)?
    let delete: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { Button("common.cancel", systemImage: "xmark", action: cancel) }
        if let selectAll {
            ToolbarSpacer(.fixed, placement: .topBarLeading)
            ToolbarItem(placement: .topBarLeading) { Button(isAll ? "trash.deselectAll" : "trash.selectAll", action: selectAll) }
        }
        if isPicking {
            ToolbarItem(placement: .topBarTrailing) {
                Button("common.delete", systemImage: "trash.fill", action: delete)
                    .buttonStyle(.glassProminent)
                    .tint(.red)
            }
        }
    }
}

/// 여러 장을 지운 바로 뒤에 엄지가 닿는 가운데 아래에서 되돌린다.
struct UndoBar: View {
    let action: () -> Void

    var body: some View {
        UndoButton(action: action).frame(maxWidth: .infinity).frame(height: 68)
    }
}

private struct GridCell: View {
    let shot: Shot
    let aspect: CGFloat
    let selected: Bool
    let bytes: Int64?
    let onLand: ((CGRect) -> Void)?
    let tap: (CGRect) -> Void
    @State private var frame = CGRect.zero

    var body: some View {
        Button { tap(frame) } label: {
            Color.clear.aspectRatio(aspect, contentMode: .fit)
                .overlay { ShotImage(id: shot.id, size: .cell, fill: true, isShown: true) }
                .overlay(alignment: .topLeading) {
                    if let bytes {
                        Text(bytes, format: .byteCount(style: .file))
                            .font(.footnote.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(.black.opacity(0.55), in: Capsule())
                            .padding(6)
                    }
                }
                .checked(selected)
                .overlay(alignment: .bottomLeading) { if shot.kind == .video { VideoLength(id: shot.id) } }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            frame = $0
            onLand?($0)
        }
        .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item"))
        .accessibilityValue(bytes?.formatted(.byteCount(style: .file)) ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct VideoLength: View {
    let id: String
    @Environment(PhotoLibraryService.self) private var photos

    var body: some View {
        let seconds = photos.assets[id]?.duration ?? 0
        Text(Duration.seconds(seconds.isFinite ? seconds.rounded(.down) : 0),
             format: .time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.white)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(.black.opacity(0.55), in: .rect(cornerRadius: 5))
            .padding(6)
    }
}
