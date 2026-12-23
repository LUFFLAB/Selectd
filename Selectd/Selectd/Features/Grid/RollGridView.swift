import Photos
import SwiftUI

/// 보던 날의 모든 사진. 가로로 쓸거나 골라서 한꺼번에 정한다.
struct RollGridView: View {
    let model: FeedModel
    let roll: Roll
    let focus: String?
    let hidden: String?
    let onLand: (CGRect) -> Void
    let open: (String, CGRect) -> Void
    let openCalendar: () -> Void

    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var pinched = false
    /// 방금 이 격자에서 한꺼번에 정한 시점. 그 뒤로 달라지지 않았을 때만 되돌린다.
    @State private var decided: Int?

    private static let gap: CGFloat = 2

    private var shots: [Shot] { model.pages(in: roll).flatMap(\.shots) }

    var body: some View {
        let shots = shots
        NavigationStack {
            GeometryReader { proxy in
                let columns = shots.count > 60 ? 4 : 3
                let pitch = (proxy.size.width + Self.gap) / CGFloat(columns)
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: columns),
                                  spacing: Self.gap) {
                            ForEach(shots) { shot in
                                GridCell(shot: shot, pending: model.decisions.decision(for: shot.id) == nil,
                                         selecting: selecting, selected: selection.contains(shot.id),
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
                        .gesture(PhotoRangeGesture(ids: shots.map(\.id), pitch: pitch, columns: columns, selection: Binding(
                            get: { selection },
                            set: { value in
                                guard value != selection else { return }
                                selection = value
                                if !value.isEmpty { selecting = true }
                                Haptic.cut.play()
                            }
                        )))
                    }
                    .scrollEdgeEffectHidden(true, for: .bottom)
                    .onAppear { if let focus { reader.scrollTo(focus, anchor: .center) } }
                }
            }
            .background(Color.canvas)
            .simultaneousGesture(MagnifyGesture().onChanged { value in
                guard value.magnification < 0.8, !pinched else { return }
                pinched = true
                openCalendar()
            }.onEnded { _ in pinched = false })
            .navigationTitle(selection.isEmpty ? title : photoCount(selection.count))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar(shots) }
        }
        .tint(.primary)
        .onChange(of: shots) { _, left in
            selection.formIntersection(left.map(\.id))
            if left.isEmpty { openCalendar() }
        }
    }

    private var title: String {
        guard let day = roll.day else {
            return String(localized: roll.id == Roll.screenshotsID ? "sort.screenshots" : roll.id == Roll.videosID ? "media.videos" : "photo.item")
        }
        return dayTitle(day)
    }

    @ToolbarContentBuilder
    private func toolbar(_ shots: [Shot]) -> some ToolbarContent {
        if selecting {
            ToolbarItem(placement: .topBarLeading) {
                let all = selection.count == shots.count
                Button(all ? "trash.deselectAll" : "trash.selectAll") {
                    selection = all ? [] : Set(shots.map(\.id))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("common.cancel", action: finish)
            }
            ToolbarItem(placement: .bottomBar) {
                Button { decide(.trashed) } label: {
                    Label { Text("common.delete") } icon: { Image(systemName: "trash") }
                }
                .tint(Color.cut)
                .disabled(selection.isEmpty)
            }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button("library.keep") { decide(.kept) }.disabled(selection.isEmpty)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Button("calendar.title", systemImage: "calendar", action: openCalendar)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("common.select") { selecting = true }
            }
            if let decided, model.decisions.revision == decided {
                ToolbarItem(placement: .bottomBar) {
                    Button("home.action.undo", systemImage: "arrow.uturn.backward") {
                        withAnimation(.snappy(duration: 0.3)) { _ = model.undo() }
                        self.decided = nil
                        Haptic.undo.play()
                    }
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
            }
        }
    }

    private func toggle(_ id: String) {
        if selection.remove(id) == nil { selection.insert(id) }
        Haptic.cut.play()
    }

    private func decide(_ decision: PhotoDecision) {
        let ids = shots.map(\.id).filter(selection.contains)
        let before = model.decisions.revision
        guard withAnimation(.snappy(duration: 0.3), { model.decide(ids, decision) }) else { return }
        decided = model.decisions.revision == before ? nil : model.decisions.revision
        (decision == .trashed ? Haptic.drop : .circle).play()
        finish()
    }

    private func finish() {
        selecting = false
        selection = []
    }
}

private struct GridCell: View {
    let shot: Shot
    let pending: Bool
    let selecting: Bool
    let selected: Bool
    let onLand: ((CGRect) -> Void)?
    let tap: (CGRect) -> Void
    @State private var frame = CGRect.zero

    var body: some View {
        Button { tap(frame) } label: {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { ShotImage(id: shot.id, size: .cell, fill: true) }
                .overlay(alignment: .bottomTrailing) { if shot.kind == .video { VideoLength(id: shot.id) } }
                .overlay(alignment: .topTrailing) {
                    if !pending {
                        GreaseCircle().stroke(Color.grease, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                            .frame(width: 15, height: 15)
                            .shadow(color: .black.opacity(0.4), radius: 1.5)
                            .padding(7)
                    }
                }
                .overlay { if selected { Color.black.opacity(0.32) } }
                .overlay(alignment: .bottomTrailing) {
                    if selecting {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title3.weight(.semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(selected ? AnyShapeStyle(.black) : AnyShapeStyle(.white), .white)
                            .shadow(color: .black.opacity(selected ? 0 : 0.5), radius: 2)
                            .padding(6)
                    }
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            frame = $0
            onLand?($0)
        }
        .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item"))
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
            .shadow(color: .black.opacity(0.7), radius: 2)
            .padding(6)
    }
}
