import SwiftUI

/// 정리 탭의 첫 화면. 날짜를 고르거나 아래에서 하던 묶음을 이어 간다. 정리한 날은 색이 돌아온다.
struct CalendarView: View {
    let model: FeedModel
    let open: (_ roll: String, _ shot: String?, _ from: CGRect) -> Void

    @State private var months: [Month]
    @State private var position: ScrollPosition

    struct Month: Identifiable, Equatable {
        let id: String
        let start: Date
        /// 첫 주의 빈칸은 nil
        let days: [Date?]
    }

    init(model: FeedModel, open: @escaping (_ roll: String, _ shot: String?, _ from: CGRect) -> Void) {
        self.model = model
        self.open = open
        let months = Self.months(model.index)
        _months = State(initialValue: months)
        let day = model.index.rolls[model.upNext?.roll.id ?? ""]?.day ?? months.last?.start ?? .now
        let month = Self.id(of: day)
        // 마지막 달을 가운데에 맞추면 아직 그리지 않은 달의 높이를 짐작하다 한참 위에서 멈춘다.
        // 한 화면에 다 들어가는 달력을 끝에 맞추면 아래로 밀려 내려온다.
        let rows = months.reduce(0) { $0 + 1 + ($1.days.count + 6) / 7 }
        _position = State(initialValue: rows <= 6 ? ScrollPosition(edge: .top)
            : month == months.last?.id ? ScrollPosition(edge: .bottom) : ScrollPosition(id: month, anchor: .center))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 30) {
                ForEach(months) { month in
                    MonthView(month: month, model: model, current: model.paused?.roll.id, open: open)
                        .padding(.horizontal, 10)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 12)
        }
        .scrollPosition($position, anchor: .center)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .onChange(of: model.index.days) { _, _ in months = Self.months(model.index) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let next = model.upNext {
                NextBar(roll: next.roll, shot: next.shot, left: next.roll.shots.filter(model.isPending)) { open(next.roll.id, next.shot.id, $0) }
            }
        }
        .background(Color.canvas)
        .navigationTitle("tab.deck")
        .navigationBarTitleDisplayMode(.inline)
    }

    static func id(of date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)"
    }

    /// 사진이 있는 주만, 오래된 달부터
    static func months(_ index: RollIndex, calendar: Calendar = .current) -> [Month] {
        var seen = Set<String>()
        return index.days.reversed().compactMap { id in
            guard let day = index.rolls[id]?.day, seen.insert(Self.id(of: day, calendar: calendar)).inserted,
                  let span = calendar.dateInterval(of: .month, for: day),
                  let count = calendar.range(of: .day, in: .month, for: day)?.count else { return nil }
            let lead = (calendar.component(.weekday, from: span.start) - calendar.firstWeekday + 7) % 7
            let days: [Date?] = Array(repeating: nil, count: lead)
                + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: span.start) }
            let weeks = stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min(days.count, $0 + 7)]) }.filter { week in
                week.contains { date in
                    date.map { index.rolls[Roll.key(for: calendar.dateComponents([.year, .month, .day], from: $0))] != nil } ?? false
                }
            }
            return Month(id: Self.id(of: day, calendar: calendar), start: span.start, days: weeks.flatMap { $0 })
        }
    }
}

/// 음악 앱의 재생 막대처럼 메뉴 위에 붙는 다음 차례. 하던 묶음이 있으면 보던 사진부터 이어진다.
private struct NextBar: View {
    let roll: Roll
    let shot: Shot
    let left: [Shot]
    let open: (CGRect) -> Void
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(PlaceNames.self) private var names
    @State private var frame = CGRect.zero

    var body: some View {
        Button { open(frame) } label: {
            HStack(spacing: 12) {
                ShotImage(id: shot.id, size: .strip, fill: true)
                    .frame(width: 46, height: 46)
                    .clipShape(.rect(cornerRadius: 9))
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                VStack(alignment: .leading, spacing: 1) {
                    Text(rollTitle(roll, in: photos.index, names: names)).font(.subheadline.weight(.semibold)).lineLimit(1)
                    HStack(spacing: 7) {
                        if let area = spot.flatMap(names.area) { Text(area).lineLimit(1) }
                        ShotCounts(left)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
            }
            .padding(.leading, 9)
            .padding(.trailing, 18)
            .frame(height: 64)
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .accessibilityElement(children: .combine)
        .task(id: roll.id) { if let spot { await names.find([spot]) } }
    }

    private var spot: Spot? { HomePicks.spot(of: roll) }
}

private struct MonthView: View {
    let month: CalendarView.Month
    let model: FeedModel
    let current: String?
    let open: (String, String?, CGRect) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(month.start, format: .dateTime.month(.wide)).font(.title.weight(.bold))
                Text(month.start, format: .dateTime.year()).font(.title3).foregroundStyle(.secondary)
            }
            .padding(.leading, 4)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 3) {
                ForEach(Array(month.days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        let id = Roll.key(for: Calendar.current.dateComponents([.year, .month, .day], from: day))
                        DayCell(day: day, roll: model.index.rolls[id], model: model,
                                current: id == current, open: open)
                    } else {
                        Color.clear.aspectRatio(0.82, contentMode: .fit)
                    }
                }
            }
        }
    }
}

private struct DayCell: View {
    let day: Date
    let roll: Roll?
    let model: FeedModel
    let current: Bool
    let open: (String, String?, CGRect) -> Void
    @State private var frame = CGRect.zero

    var body: some View {
        let number = Calendar.current.component(.day, from: day)
        if let roll {
            // 하다가 나온 날은 이어서 볼 사진을 보여 준다.
            let cover = current ? model.paused?.shot : model.cover(of: roll)
            let total = roll.shots.count
            let left = model.remaining(in: roll)
            let done = total == 0 ? 1 : CGFloat(total - left) / CGFloat(total)
            Button { open(roll.id, current ? cover?.id : nil, frame) } label: {
                Color.primary.opacity(0.07)
                    .overlay {
                        if let cover {
                            ShotImage(id: cover.id, size: .cell, fill: true)
                                .saturation(0)
                                .opacity(0.62)
                                .overlay {
                                    // 정리한 만큼 아래에서부터 색이 찬다.
                                    ShotImage(id: cover.id, size: .cell, fill: true)
                                        .mask(alignment: .bottom) {
                                            GeometryReader { box in
                                                Color.black.frame(height: box.size.height * done)
                                                    .frame(maxHeight: .infinity, alignment: .bottom)
                                            }
                                        }
                                }
                        }
                    }
                    .aspectRatio(0.82, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        Text(number, format: .number)
                            .font(.footnote.weight(.bold).monospacedDigit())
                            .foregroundStyle(cover == nil ? Color.primary : .white)
                            .shadow(color: .black.opacity(cover == nil ? 0 : 0.7), radius: 2)
                            .padding(5)
                    }
                    .clipShape(.rect(cornerRadius: 5))
                    .overlay {
                        if current { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary, lineWidth: 2.5).padding(-4) }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(cover == nil)
            .zIndex(current ? 1 : 0)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                frame = $0
            }
            .accessibilityLabel(Text(day, format: .dateTime.month().day()))
            .accessibilityValue(left == 0 ? String(localized: "sort.finished") : Tally(left, of: roll.shots).total)
        } else {
            Color.clear
                .aspectRatio(0.82, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    Text(number, format: .number).font(.footnote.monospacedDigit()).foregroundStyle(.secondary).opacity(0.75).padding(5)
                }
                .accessibilityHidden(true)
        }
    }
}
