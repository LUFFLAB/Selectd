import SwiftUI

struct HomeView: View {
    let model: FeedModel
    let active: Bool
    let open: (_ roll: String, _ shot: String?, _ from: CGRect) -> Void
    let go: (MainView.Route) -> Void
    let openCalendar: () -> Void

    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(PlaceNames.self) private var names
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var picks = HomePicks()

    private static let margin: CGFloat = 18

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if !picks.groups.isEmpty || picks.resume != nil {
                    VStack(spacing: 10) {
                        if let resume = picks.resume { resumeRow(resume) }
                        collections
                    }
                    .padding(.horizontal, Self.margin)
                }
                shelf("home.dates", picks.days, kind: .day)
                shelf("home.trips", picks.trips, kind: .album)
                shelf("home.places", picks.places, kind: .album)
                shelf("home.years", picks.years, kind: .year)
            }
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .overlay {
            if !photos.hasLoaded {
                ProgressView()
            } else if picks.isEmpty, !model.index.days.isEmpty {
                ContentUnavailableView("sort.finished", systemImage: "checkmark.circle")
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text(verbatim: "Selectd").font(.title3.weight(.bold)).fixedSize()
            }
            .sharedBackgroundVisibility(.hidden)
            if MorePhotosButton.isNeeded {
                ToolbarItem(placement: .topBarTrailing) { MorePhotosButton() }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("calendar.title", systemImage: "calendar", action: openCalendar)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: active, initial: true) { gather() }
        .onChange(of: decisions.revision) { gather() }
        .onChange(of: photos.loads) { gather() }
        .onChange(of: photos.lookAlikes) { gather() }
        .onChange(of: names.names) { gather() }
        .onChange(of: model.paused?.shot.id) { gather() }
        .task(id: photos.loads) {
            await names.find((model.index.trips + model.index.places).map(\.spot))
        }
        .task(id: picks.dayIDs) {
            await names.find(picks.dayIDs.compactMap { model.index.rolls[$0] }.compactMap(HomePicks.spot))
        }
    }

    private func gather() {
        guard active else { return }
        picks = HomePicks(model: model, names: names, sizes: photos.sizes, matches: photos.lookAlikes)
        if model.paused == nil { photos.fetchAhead(picks.openers) }
    }

    @ViewBuilder
    private var collections: some View {
        let groups = picks.groups
        if groups.count >= 2 && !typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 10) {
                ForEach(groups.prefix(2)) { group in collection(group, compact: false) }
            }
            ForEach(groups.dropFirst(2)) { group in collection(group, compact: true) }
        } else {
            ForEach(groups) { group in collection(group, compact: true) }
        }
    }

    private func collection(_ group: HomePicks.Group, compact: Bool) -> some View {
        let color: Color = switch group.id {
        case .scenes: .teal
        case .grid(Roll.screenshotsID): .orange
        case .grid: .indigo
        }
        return Button { go(group.id) } label: {
            Group {
                if compact {
                    HStack(spacing: 10) {
                        groupArt(group).frame(width: 82, height: 68)
                        groupLabel(group)
                        Spacer(minLength: 0)
                        chevron
                    }
                    .padding(.leading, 6)
                    .padding(.trailing, 16)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            groupLabel(group)
                            Spacer(minLength: 0)
                            chevron
                        }
                        .padding(.horizontal, 15)
                        .padding(.top, 14)
                        groupArt(group).frame(height: 84)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .background(color.opacity(0.12))
            .clipShape(.rect(cornerRadius: 20))
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
    }

    private func groupLabel(_ group: HomePicks.Group) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(group.title).font(.headline).minimumScaleFactor(0.88)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { groupStats(group) }.fixedSize()
                VStack(alignment: .leading, spacing: 2) { groupStats(group) }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 12 : 0)
    }

    @ViewBuilder
    private func groupStats(_ group: HomePicks.Group) -> some View {
        ShotCounts(group.shots)
        if let bytes = group.bytes {
            Text(bytes, format: .byteCount(style: .file)).monospacedDigit()
        } else if let count = group.sceneCount, count > 1 {
            Text(Tally.groups(count))
        }
    }

    private func groupArt(_ group: HomePicks.Group) -> some View {
        GeometryReader { box in
            let video = group.covers[0].kind == .video
            let ratio = video ? 1.46 : 0.86
            let width = min(box.size.width * (video ? 0.78 : 0.51), box.size.height * ratio * 1.24)
            ZStack {
                ForEach(Array(group.covers.enumerated().reversed()), id: \.element.id) { place, shot in
                    let side: CGFloat = place == 0 ? 0 : (place == 1 ? -1 : 1)
                    ShotImage(id: shot.id, size: .cell, fill: true)
                        .frame(width: width, height: width / ratio)
                        .overlay {
                            if video && place == 0 {
                                Image(systemName: "play.fill").font(.caption.bold()).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                    .foregroundStyle(.white).padding(9).background(.black.opacity(0.45), in: Circle())
                                    .offset(y: -6)
                            }
                        }
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.9), lineWidth: 2) }
                        .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
                        .rotationEffect(.degrees(side * (video ? 7 : 13) + (place == 0 ? -3 : 0)))
                        .offset(x: side * box.size.width * (video ? 0.09 : 0.19), y: abs(side) * 11)
                }
            }
            .frame(width: box.size.width, height: box.size.height, alignment: .top)
            .offset(y: 5)
        }
        .accessibilityHidden(true)
    }

    private func resumeRow(_ pick: HomePicks.Pick) -> some View {
        PickButton(pick: pick, open: open) { land in
            HStack(spacing: 12) {
                ShotImage(id: pick.covers[0].id, size: .strip, fill: true)
                    .frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 12)).modifier(land)
                VStack(alignment: .leading, spacing: 3) {
                    Text("home.resume").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text(pick.title).font(.subheadline.weight(.semibold))
                        if let detail = pick.detail, !typeSize.isAccessibilitySize {
                            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    ShotCounts(pick.shots).font(.caption).foregroundStyle(.secondary)
                }
                Image(systemName: "play.fill").font(.subheadline).accessibilityHidden(true)
            }
            .padding(.trailing, 8)
            .padding(.bottom, 4)
        }
    }

    private enum Shelf { case day, album, year }

    @ViewBuilder
    private func shelf(_ title: LocalizedStringKey, _ picks: [HomePicks.Pick], kind: Shelf) -> some View {
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader).padding(.horizontal, Self.margin)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(picks) { pick in
                            PickButton(pick: pick, open: open) { land in
                                album(pick, kind: kind, land: land)
                            }
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, Self.margin, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
            }
        }
    }

    private func album(_ pick: HomePicks.Pick, kind: Shelf, land: Landing) -> some View {
        let width: CGFloat = typeSize.isAccessibilitySize ? 262 : kind == .album ? 240 : kind == .day ? 154 : 122
        let height: CGFloat = kind == .album ? 152 : kind == .day ? 136 : 90
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                cover(pick.covers[0]).modifier(land)
                if pick.covers.count > 1 {
                    VStack(spacing: 2) {
                        ForEach(pick.covers.dropFirst()) { cover($0) }
                    }
                    .frame(width: width * 0.34)
                }
            }
            .frame(width: width, height: height)
            .overlay {
                if kind == .year, !typeSize.isAccessibilitySize {
                    Color.black.opacity(0.36)
                    VStack(spacing: 3) {
                        Text(pick.title).font(.headline)
                        ShotCounts(pick.shots).font(.caption)
                    }
                    .foregroundStyle(.white)
                    .shadow(radius: 3)
                }
            }
            .overlay(alignment: .topLeading) {
                if let highlight = pick.highlight {
                    Text(highlight).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(.black.opacity(0.6), in: Capsule()).padding(7)
                }
            }
            .clipShape(.rect(cornerRadius: 15))
            if kind != .year || typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    Text(pick.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { details(pick) }.fixedSize()
                        VStack(alignment: .leading, spacing: 2) { details(pick) }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: width, alignment: .leading)
    }

    @ViewBuilder
    private func details(_ pick: HomePicks.Pick) -> some View {
        if let detail = pick.detail { Text(detail).lineLimit(1) }
        ShotCounts(pick.shots)
    }

    private func cover(_ shot: Shot) -> some View {
        Color.clear.overlay { ShotImage(id: shot.id, size: .cell, fill: true) }.clipped()
    }
}

private struct Landing: ViewModifier {
    final class Box { var frame = CGRect.zero }
    let box: Box

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { box.frame = $0 }
    }
}

private struct PickButton<Content: View>: View {
    let pick: HomePicks.Pick
    let open: (String, String?, CGRect) -> Void
    @ViewBuilder let content: (Landing) -> Content
    @State private var box = Landing.Box()

    var body: some View {
        Button { open(pick.id, pick.covers.first?.id, box.frame) } label: {
            content(Landing(box: box)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
