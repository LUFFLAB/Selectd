import SwiftUI

/// 앱의 첫 화면. 정리할 만한 사진을 종류에 맞는 모양으로 늘어놓는다.
struct HomeView: View {
    let model: FeedModel
    /// 정리하는 동안에는 가려진 추천을 다시 계산하지 않는다.
    let active: Bool
    let open: (_ roll: String, _ shot: String?, _ from: CGRect) -> Void
    let go: (MainView.Route) -> Void
    let openCalendar: () -> Void

    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(PlaceNames.self) private var names
    @State private var picks = HomePicks()
    @State private var width: CGFloat = 0

    private static let margin: CGFloat = 16

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if !picks.banners.isEmpty { banners }
                if !picks.tiles.isEmpty { tiles }
                clips
                trips
                places
                years
                recent
            }
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Color.canvas)
        .overlay {
            if picks.isEmpty, !model.index.days.isEmpty { Text("sort.finished").font(.headline).foregroundStyle(.secondary) }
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
        picks = HomePicks(model: model, photos: photos, names: names)
        // 누르면 바로 보일 사진부터 받아 둔다. 정리하는 동안에는 넘기기가 받을 차례를 정한다.
        if model.paused == nil { photos.fetchAhead(picks.openers) }
    }

    private func press(_ pick: HomePicks.Pick, _ rect: CGRect) {
        switch pick.target {
        case .deck(let roll, let shot): open(roll, shot, rect)
        case .page(let route): go(route)
        }
    }

    // MARK: - 배너

    private var banners: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
                ForEach(picks.banners) { pick in
                    PickButton(pick: pick, press: press) { land in
                        banner(pick).modifier(land)
                    }
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, Self.margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .frame(height: 208)
    }

    private func banner(_ pick: HomePicks.Pick) -> some View {
        HStack(spacing: 2) {
            ForEach(pick.covers.prefix(3)) { shot in
                Color.clear.overlay { ShotImage(id: shot.id, size: .full, fill: true) }.clipped()
            }
        }
        .overlay {
            LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .center, endPoint: .bottom)
        }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pick.kicker).font(.caption.weight(.semibold)).opacity(0.85)
                Text(pick.title).font(.title3.weight(.bold)).lineLimit(1)
                details(pick).font(.caption).opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(14)
        }
        .frame(width: max(1, width - Self.margin * 2 - (picks.banners.count > 1 ? 18 : 0)), height: 208)
        .clipShape(.rect(cornerRadius: 18))
    }

    // MARK: - 바로가기

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(picks.tiles) { pick in
                PickButton(pick: pick, press: press) { land in
                    HStack(spacing: 10) {
                        ShotImage(id: pick.covers[0].id, size: .strip, fill: true).frame(width: 54, height: 54).clipped().modifier(land)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(pick.title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.85)
                            details(pick).font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.85)
                        }
                        Spacer(minLength: 4)
                    }
                    .background(.primary.opacity(0.06))
                    .clipShape(.rect(cornerRadius: 10))
                }
            }
        }
        .padding(.horizontal, Self.margin)
    }

    // MARK: - 줄마다 다른 모양

    private var clips: some View {
        shelf("home.large", picks.clips, spacing: 8, more: .grid(Roll.largeID)) { pick, land in
            ShotImage(id: pick.covers[0].id, size: .cell, fill: true)
                .frame(width: 112, height: 190)
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(pick.title).font(.subheadline.weight(.bold))
                        Text(pick.detail).font(.caption2).opacity(0.85)
                    }
                    .monospacedDigit().foregroundStyle(.white).padding(10)
                }
                .clipShape(.rect(cornerRadius: 12))
                .modifier(land)
        }
    }

    private var trips: some View {
        shelf("home.trips", picks.trips, spacing: 12) { pick, land in album(pick, land) }
    }

    private var places: some View {
        shelf("home.places", picks.places, spacing: 12) { pick, land in album(pick, land) }
    }

    /// 한 장으로는 어디였는지 떠오르지 않아 큰 사진 하나와 작은 사진 둘을 함께 놓는다.
    private func album(_ pick: HomePicks.Pick, _ land: Landing) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 2) {
                cover(pick.covers[0], .cell).modifier(land)
                if pick.covers.count > 2 {
                    VStack(spacing: 2) { ForEach(pick.covers[1...2]) { cover($0, .cell) } }.frame(width: 82)
                }
            }
            .frame(width: 252, height: 166)
            .clipShape(.rect(cornerRadius: 12))
            label(pick)
        }
        .frame(width: 252)
    }

    private func cover(_ shot: Shot, _ size: PhotoLibraryService.ImageSize) -> some View {
        Color.clear.overlay { ShotImage(id: shot.id, size: size, fill: true) }.clipped()
    }

    private var years: some View {
        shelf("home.years", picks.years, spacing: 8) { pick, land in
            ShotImage(id: pick.covers[0].id, size: .cell, fill: true)
                .frame(width: 128, height: 76)
                .overlay { Color.black.opacity(0.32) }
                .overlay {
                    VStack(spacing: 0) {
                        Text(pick.title).font(.headline)
                        details(pick).font(.caption2).opacity(0.85)
                    }
                    .foregroundStyle(.white)
                }
                .clipShape(.rect(cornerRadius: 10))
                .modifier(land)
        }
    }

    @ViewBuilder
    private var recent: some View {
        if !picks.recent.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                heading("home.recent")
                ForEach(picks.recent) { pick in
                    PickButton(pick: pick, press: press) { land in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(pick.title).font(.footnote.weight(.semibold))
                                details(pick).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            HStack(spacing: 3) {
                                ForEach(Array(pick.covers.enumerated()), id: \.element.id) { place, shot in
                                    let image = ShotImage(id: shot.id, size: .strip, fill: true).frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 6))
                                    if place == 0 { image.modifier(land) } else { image }
                                }
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
                .padding(.horizontal, Self.margin)
            }
        }
    }

    private func label(_ pick: HomePicks.Pick) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(pick.title).font(.footnote.weight(.semibold)).lineLimit(1)
            details(pick).font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.8)
        }
    }

    /// 어디서 찍었는지, 언제인지 다음에 남은 사진과 동영상 수
    private func details(_ pick: HomePicks.Pick) -> some View {
        HStack(spacing: 7) {
            if !pick.detail.isEmpty { Text(pick.detail).monospacedDigit().lineLimit(1) }
            if !pick.shots.isEmpty { ShotCounts(pick.shots) }
        }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.headline).accessibilityAddTraits(.isHeader).padding(.horizontal, Self.margin)
    }

    @ViewBuilder
    private func shelf(_ title: LocalizedStringKey, _ picks: [HomePicks.Pick], spacing: CGFloat, more: MainView.Route? = nil,
                       @ViewBuilder card: @escaping (HomePicks.Pick, Landing) -> some View) -> some View {
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if let more {
                    Button { go(more) } label: {
                        HStack(spacing: 4) {
                            heading(title).padding(.trailing, -Self.margin)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    heading(title)
                }
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(picks) { pick in
                            PickButton(pick: pick, press: press) { card(pick, $0) }
                        }
                    }
                }
                .contentMargins(.horizontal, Self.margin, for: .scrollContent)
                .scrollIndicators(.hidden)
            }
        }
    }
}

/// 누르면 이 사진이 그 자리에서 커지며 열린다. 스크롤하는 동안 화면을 다시 그리지 않도록 자리는 따로 적어 둔다.
private struct Landing: ViewModifier {
    final class Box { var frame = CGRect.zero }
    let box: Box

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { box.frame = $0 }
    }
}

private struct PickButton<Content: View>: View {
    let pick: HomePicks.Pick
    let press: (HomePicks.Pick, CGRect) -> Void
    @ViewBuilder let content: (Landing) -> Content
    @State private var box = Landing.Box()

    var body: some View {
        Button { press(pick, box.frame) } label: { content(Landing(box: box)).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
    }
}
