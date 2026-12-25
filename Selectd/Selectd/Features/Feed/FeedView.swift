import Photos
import SwiftUI

struct FeedView: View {
    let model: FeedModel
    let active: Bool
    let onStage: (CGRect) -> Void
    let openGrid: (FeedModel.Burst?) -> Void
    let trashed: Int
    /// 접힌 메뉴에는 고르던 탭의 아이콘이 남고, 누르면 그 탭으로 돌아간다.
    let isFromHome: Bool
    let leave: () -> Void
    let openTrash: () -> Void

    @Environment(PhotoLibraryService.self) private var photos
    @Environment(ReviewRequestManager.self) private var reviews
    @Environment(PlaceNames.self) private var names
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var comeback: FeedStage.Comeback?

    var body: some View {
        VStack(spacing: 0) {
            header
            FeedStage(model: model, active: active, comeback: comeback, onPinch: { openGrid(nil) })
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onStage($0) }
                .overlay(alignment: .bottom) {
                    burstButton.animation(reduceMotion ? nil : .snappy(duration: 0.28), value: model.burst == nil)
                }
                .zIndex(1)
            footer
        }
        .environment(\.colorScheme, .dark)
        .disabled(!active)
        .onChange(of: model.shotID, initial: true) { _, _ in
            photos.warm(model.nearby.map(\.id), .full)
            if active { fetchAhead() }
        }
        .onChange(of: active) { _, on in if on { fetchAhead() } }
        .onChange(of: model.shotID) { _, _ in reviews.recordSwipe() }
    }

    /// 바로 다음 몇 장은 이미 읽는 중이므로 그 뒤부터 받아 둔다.
    private func fetchAhead() {
        let near = Set(model.nearby.map(\.id))
        photos.fetchAhead(model.queue(30).map(\.id).filter { !near.contains($0) })
    }

    // MARK: - 위

    private var header: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(model.roll.map { rollTitle($0, in: model.index, names: names) } ?? "").font(.headline).lineLimit(1)
                Text(subtitle)
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
                    .contentTransition(.numericText(countsDown: true))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: model.remaining)
                    .lineLimit(2)
            }
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 52)
            .padding(.vertical, 4)
            gridButton.frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(minHeight: 56)
    }

    private var subtitle: String {
        [model.yearsAgo.map(yearsAgo), model.roll.map { Tally(model.remaining, of: $0.shots).left }].compactMap { $0 }.joined(separator: " · ")
    }

    private var gridButton: some View {
        Button { openGrid(nil) } label: {
            Image(systemName: "square.grid.3x3").font(.body.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("moments.grid")
    }

    // MARK: - 아래

    /// 이어 찍은 사진일 때만 보인다. 몇 장이 있는지 바로 보이도록 실제 사진을 겹쳐 놓는다. 누르기 전에는 다른 사진과 똑같이 한 장씩 넘어간다.
    @ViewBuilder
    private var burstButton: some View {
        if let burst = model.burst {
            Button { openGrid(burst) } label: {
                HStack(spacing: 11) {
                    HStack(spacing: -20) {
                        ForEach(Array(burst.shots.prefix(3).enumerated()), id: \.element.id) { place, shot in
                            ShotImage(id: shot.id, size: .strip, fill: true)
                                .frame(width: 44, height: 44)
                                .clipShape(.rect(cornerRadius: 9))
                                .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.white, lineWidth: 1.5) }
                                .zIndex(Double(-place))
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("home.series").font(.caption.weight(.medium)).opacity(0.8)
                        Text(Tally(burst.shots).total).font(.headline.monospacedDigit()).contentTransition(.numericText(countsDown: true))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
                .foregroundStyle(.white)
                .padding(.leading, 9)
                .padding(.trailing, 20)
                .padding(.vertical, 9)
                .contentShape(.rect(cornerRadius: 20))
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
        }
    }

    /// 정리하는 동안 접힌 메뉴. 고르던 탭과 휴지통이 두 끝에 남는다.
    private var footer: some View {
        ZStack {
            UndoButton {
                guard let change = withAnimation(reduceMotion ? nil : .snappy(duration: 0.3), { model.undo() }) else { return }
                comeback = .init(side: change.marks.first?.decision == .trashed ? -1 : 1)
            }
            .opacity(model.decisions.lastChange == nil ? 0 : 1)
            .disabled(model.decisions.lastChange == nil)
            HStack {
                corner(isFromHome ? "tab.home" : "tab.deck", isFromHome ? "house.fill" : "rectangle.stack.fill", action: leave)
                Spacer()
                corner("tab.trash", "trash.fill", action: openTrash)
                    .overlay(alignment: .topTrailing) {
                        if trashed > 0 {
                            Text(trashed, format: .number)
                                .font(.caption.monospacedDigit()).foregroundStyle(.white)
                                .contentTransition(.numericText())
                                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: trashed)
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                                .background(.red, in: Capsule())
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityValue(trashed.formatted())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 21)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(height: 72)
    }

    private func corner(_ title: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title3).frame(width: 58, height: 58).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(title)
    }
}

/// 정리 화면과 격자에서 같은 자리에 놓는 되돌리기
struct UndoButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            action()
            Haptic.undo.play()
        } label: {
            Image(systemName: "arrow.uturn.backward").font(.title3.weight(.semibold))
                .frame(width: 50, height: 50)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("home.action.undo")
    }
}

/// 이름을 아직 모르는 곳은 날짜로 부른다.
@MainActor
func rollTitle(_ roll: Roll, in index: RollIndex, names: PlaceNames) -> String {
    if let day = roll.day { return dayTitle(day) }
    if let outing = (index.trips + index.places).first(where: { $0.id == roll.id }) {
        return (outing.dates == nil ? names.area(outing.spot) : names.city(outing.spot)) ?? outing.dates.map(spanTitle) ?? String(localized: "photo.item")
    }
    if let year = index.years.first(where: { RollIndex.yearID($0) == roll.id }) { return yearTitle(year) }
    switch roll.id {
    case Roll.screenshotsID: return String(localized: "sort.screenshots")
    case Roll.largeID: return String(localized: "home.large")
    case Roll.videosID: return String(localized: "home.videos")
    default: return String(localized: "photo.item")
    }
}

func yearTitle(_ year: Int) -> String {
    let date = Calendar.current.date(from: DateComponents(year: year, month: 7)) ?? .now
    return date.formatted(.dateTime.year())
}

/// 올해가 아니면 연도까지 적는다.
func spanTitle(_ dates: ClosedRange<Date>) -> String {
    let thisYear = Calendar.current.isDate(dates.upperBound, equalTo: .now, toGranularity: .year)
    let style = Date.IntervalFormatStyle().month(.abbreviated).day()
    guard !Calendar.current.isDate(dates.lowerBound, inSameDayAs: dates.upperBound) else { return dayTitle(dates.lowerBound) }
    return (dates.lowerBound..<dates.upperBound).formatted(thisYear ? style : style.year())
}

/// 여러 번 간 곳은 처음과 마지막 달을 적는다.
func monthsTitle(_ dates: ClosedRange<Date>) -> String {
    let style = Date.FormatStyle.dateTime.year().month(.abbreviated)
    guard !Calendar.current.isDate(dates.lowerBound, equalTo: dates.upperBound, toGranularity: .month) else { return dates.lowerBound.formatted(style) }
    return (dates.lowerBound..<dates.upperBound).formatted(Date.IntervalFormatStyle().year().month(.abbreviated))
}

extension View {
    func photoError(_ message: Binding<String?>) -> some View {
        alert("library.error", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("common.done", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
