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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picks = HomePicks()
    @State private var page: HomePicks.Spotlight.ID?

    private static let margin: CGFloat = 18

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if !picks.spotlights.isEmpty || picks.resume != nil {
                    VStack(spacing: 16) {
                        carousel
                        if let resume = picks.resume { resumeRow(resume).padding(.horizontal, Self.margin) }
                    }
                }
                shelf("home.dates", picks.shelfDays, kind: .day)
                shelf("home.trips", picks.shelfTrips, kind: .album)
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
        let next = HomePicks(model: model, names: names, sizes: photos.sizes, matches: photos.lookAlikes)
        page = next.page(keeping: page, from: picks)
        picks = next
        if model.paused == nil { photos.fetchAhead(picks.openers) }
    }

    @ViewBuilder
    private var carousel: some View {
        let cards = picks.spotlights
        if cards.count > 1 {
            let ids = cards.map(\.id)
            VStack(spacing: 10) {
                ScrollView(.horizontal) {
                    HStack(spacing: Self.margin) {
                        ForEach(cards) { card in
                            spotlight(card)
                                .containerRelativeFrame(.horizontal) { width, _ in
                                    width - (typeSize.isAccessibilitySize ? 24 : min(60, width * 0.17))
                                }
                                .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] view, phase in
                                    view.scaleEffect(y: reduceMotion ? 1 : 1 - 0.05 * abs(phase.value))
                                }
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, Self.margin, for: .scrollContent)
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                .scrollPosition(id: $page, anchor: .leading)
                HStack(spacing: 5) {
                    ForEach(ids, id: \.self) { id in
                        let active = (page ?? ids.first) == id
                        Capsule().fill(.primary.opacity(active ? 0.9 : 0.15)).frame(width: active ? 16 : 6, height: 6)
                    }
                }
                .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: page)
                .accessibilityHidden(true)
            }
        } else if let card = cards.first {
            spotlight(card).padding(.horizontal, Self.margin)
        }
    }

    @ViewBuilder
    private func spotlight(_ card: HomePicks.Spotlight) -> some View {
        switch card {
        case .group(let group):
            Button { go(group.id) } label: {
                groupCover(group)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        case .day(let pick), .trip(let pick):
            PickButton(pick: pick, open: open) { land in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        symbol(pick.highlight == nil ? "suitcase.fill" : "calendar")
                        Text(pick.highlight ?? String(localized: "home.trips"))
                            .font(.subheadline.weight(.semibold))
                            .modifier(CardCaption())
                    }
                    Spacer(minLength: 16)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(pick.title).font(.title2.bold())
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { details(pick) }.fixedSize()
                            VStack(alignment: .leading, spacing: 2) { details(pick) }
                        }
                        .font(.subheadline.weight(.medium))
                    }
                    .modifier(CardCaption())
                }
                .padding(18)
                .frame(maxWidth: .infinity, minHeight: 158, maxHeight: .infinity, alignment: .leading)
                .foregroundStyle(.white)
                .background {
                    cover(pick.covers[0]).modifier(land)
                        .overlay(LinearGradient(colors: [.black.opacity(0.66), .black.opacity(0.24), .black.opacity(0.84)],
                                                startPoint: .top, endPoint: .bottom))
                }
                .clipShape(.rect(cornerRadius: 22))
            }
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.bold()).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: 34, height: 34)
            .background(.white.opacity(0.19), in: Circle())
            .accessibilityHidden(true)
    }

    private func groupCover(_ group: HomePicks.Group) -> some View {
        let icon = switch group.id {
        case .scenes: "square.stack.3d.up.fill"
        case .grid(Roll.screenshotsID): "iphone.gen3"
        case .grid: "play.fill"
        }
        let stacked = typeSize < .xxLarge
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                symbol(icon)
                Spacer(minLength: 12)
                VStack(alignment: .leading, spacing: 5) {
                    Text(group.title).font(.title3.bold()).minimumScaleFactor(0.9)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { groupStats(group) }.fixedSize()
                        VStack(alignment: .leading, spacing: 2) { groupStats(group) }
                    }
                    .font(.subheadline.weight(.medium))
                }
                .modifier(CardCaption())
            }
            .padding(.vertical, 17)
            .padding(.leading, 18)
            .padding(.trailing, stacked ? 0 : 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            if stacked {
                Color.clear.overlay { fan(group) }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 158, maxHeight: .infinity)
        .background {
            Color.black.overlay {
                cover(group.covers[0])
                    .scaleEffect(stacked ? 1.35 : 1)
                    .blur(radius: stacked ? 23 : 0)
                    .overlay(LinearGradient(colors: [.black.opacity(0.63), .black.opacity(stacked ? 0.10 : 0.42)],
                                            startPoint: .bottomLeading, endPoint: .topTrailing))
            }
        }
        .clipShape(.rect(cornerRadius: 22))
        .contentShape(.rect(cornerRadius: 22))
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

    private func fan(_ group: HomePicks.Group) -> some View {
        GeometryReader { box in
            let video = group.covers[0].kind == .video
            let width = min(box.size.width * (video ? 0.91 : 0.64), box.size.height * (video ? 1.08 : 0.7))
            ZStack {
                ForEach(Array(group.covers.enumerated().reversed()), id: \.element.id) { place, shot in
                    let side: CGFloat = place == 0 ? 0 : (place == 1 ? -1 : 1)
                    ShotImage(id: shot.id, size: .cell, fill: true)
                        .frame(width: width, height: width / (video ? 1.38 : 0.79))
                        .clipShape(.rect(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.94), lineWidth: 2) }
                        .shadow(color: .black.opacity(0.23), radius: 6, y: 3)
                        .rotationEffect(.degrees(side == 0 ? 5 : side * (video ? 7 : 15)))
                        .offset(x: side * width * (video ? 0.08 : 0.29), y: abs(side) * 19)
                }
            }
            .frame(width: box.size.width, height: box.size.height)
            .offset(x: -5, y: video ? 2 : 11)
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

private struct CardCaption: ViewModifier {
    func body(content: Content) -> some View {
        content.visualEffect { caption, proxy in
            let edge = proxy.bounds(of: .scrollView(axis: .horizontal))?.maxX ?? .infinity
            return caption.opacity(min(1, max(0, (edge - 56) / 74)))
        }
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
