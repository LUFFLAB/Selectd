import Photos
import SwiftUI

enum SimilarShots {
    static func index(at x: CGFloat, width: CGFloat, count: Int) -> Int {
        guard count > 1, width > 0 else { return 0 }
        return min(count - 1, max(0, Int(x / width * CGFloat(count))))
    }
}

struct ShotStrip: View {
    let assets: [PHAsset]
    let current: String
    let choose: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("haptic_enabled") private var haptics = true
    private var index: Int { assets.firstIndex(where: { $0.localIdentifier == current }) ?? 0 }
    private var count: Int { assets.count }

    var body: some View {
        GeometryReader { box in
            strip(width: min(CGFloat(count) * 48, max(1, box.size.width - 36)))
                .frame(maxWidth: .infinity)
        }
        .frame(height: 58)
        .sensoryFeedback(.selection, trigger: current) { _, _ in haptics }
    }

    private func strip(width: CGFloat) -> some View {
        let pitch = width / CGFloat(count)
        return HStack(spacing: 0) {
            ForEach(assets, id: \.localIdentifier) { asset in
                let id = asset.localIdentifier
                let selected = id == current
                LibraryImage(asset: asset, pixels: 180)
                    .frame(width: max(1, pitch - 3), height: 44)
                    .clipShape(.rect(cornerRadius: 9))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(.white, lineWidth: selected ? 2.5 : 0)
                    }
                    .overlay(alignment: .bottomLeading) {
                        if asset.isFavorite {
                            Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.white)
                                .shadow(radius: 2).padding(5)
                        }
                    }
                    .scaleEffect(selected ? 1.1 : 0.96)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: selected)
                    .frame(width: pitch)
                    .zIndex(selected ? 1 : 0)
            }
        }
        .frame(height: 58)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            let target = SimilarShots.index(at: drag.location.x, width: width, count: count)
            choose(assets[target].localIdentifier)
        })
        .padding(.horizontal, 7)
        .glassEffect(.regular.tint(.black.opacity(0.22)), in: .rect(cornerRadius: 18))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("sort.similar")
        .accessibilityValue(Text(verbatim: "\(index + 1) / \(count)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose(assets[(index + 1) % count].localIdentifier) }
        .accessibilityAdjustableAction { direction in
            let next = index + (direction == .increment ? 1 : -1)
            if assets.indices.contains(next) { choose(assets[next].localIdentifier) }
        }
    }
}

private struct StoryCover: View {
    let asset: PHAsset
    var selected = true
    var compact = false

    var body: some View {
        let side: CGFloat = compact ? 28 : 60
        LibraryImage(asset: asset, pixels: compact ? 96 : 208)
            .frame(width: side, height: side)
            .clipShape(.circle)
            .padding(compact ? 2 : 4)
            .overlay {
                Circle().strokeBorder(.white.opacity(selected ? 1 : 0.62),
                                      lineWidth: compact ? 1.5 : (selected ? 2.75 : 1))
            }
    }
}

struct StoryPicker: View, Animatable {
    let model: HomeViewModel
    let expanded: Bool
    var expansion: CGFloat
    let select: (HomeViewModel.Story) -> Void

    var animatableData: CGFloat {
        get { expansion }
        set { expansion = newValue }
    }

    // The row is centered on the date button. Only the covers travel back to it.
    private let rise: CGFloat = 64

    var body: some View {
        ZStack(alignment: .leading) {
            if let cover = model.remaining.first {
                StoryCover(asset: cover.asset, compact: true)
                    .padding(.leading, 18)
                    .opacity(max(0, 1 - expansion * 7))
                    .allowsHitTesting(false)
            }
            if expanded || expansion > 0 {
                row
                    .allowsHitTesting(expanded && expansion == 1)
                    .accessibilityHidden(!expanded || expansion < 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var row: some View {
        let stories = model.stories
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(stories) { story in
                        let active = model.isCurrentStory(story)
                        let asset = story.cover.asset
                        Button {
                            select(story)
                        } label: {
                            VStack(spacing: 4) {
                                cover(asset, active: active)
                                caption(asset)
                                    .font(.caption.weight(active ? .semibold : .medium).monospacedDigit())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .frame(height: 18)
                                    .opacity((expansion - 0.55) / 0.45)
                            }
                            .foregroundStyle(.white)
                            .frame(width: 76)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(asset.displayDate)
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .zIndex(active ? 1 : 0)
                        .onAppear {
                            if story.id == stories.last?.id { model.prepareStories(extend: true) }
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
            .scrollClipDisabled()
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: 90)
            .offset(y: rise + 11)
            .onAppear {
                if let story = stories.first(where: model.isCurrentStory) {
                    reader.scrollTo(story.id, anchor: .center)
                }
            }
        }
    }

    private func cover(_ asset: PHAsset, active: Bool) -> some View {
        let t = min(1, max(0, expansion))
        let scale = active ? (32 + 36 * t) / 68 : 0.22 + 0.78 * t
        let lift = rise * (1 - t) * (1 - t)
        return StoryCover(asset: asset, selected: active)
            .visualEffect { content, geometry in
                let viewport = geometry.bounds(of: .scrollView(axis: .horizontal)) ?? .zero
                let x = geometry.size.width / 2 - viewport.minX
                let edge = min(x, viewport.width - x)
                let visible = min(1, max(0, 0.5 + edge / geometry.size.width))
                return content
                    .scaleEffect(scale)
                    .offset(x: (34 - x) * (1 - t * t), y: -lift)
                    .opacity(max(visible, t * 6 - 5))
            }
            .opacity(active ? min(1, t * 7) : min(1, max(0, (t - 0.25) * 1.6)))
    }

    @ViewBuilder
    private func caption(_ asset: PHAsset) -> some View {
        if let date = asset.creationDate {
            if let current = model.current?.asset.creationDate, Calendar.current.isDate(date, inSameDayAs: current) {
                Text(date.formatted(date: .omitted, time: .shortened))
            } else {
                Text(date.formatted(.dateTime.month().day()))
            }
        } else {
            Color.clear
        }
    }
}
