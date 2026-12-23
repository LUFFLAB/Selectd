import SwiftUI

/// 정리한 날은 색이 돌아오고, 아직 남은 날은 흑백으로 기다린다.
struct CalendarView: View {
    let model: FeedModel
    let focus: String?
    let hidden: String?
    let onLand: (CGRect) -> Void
    let open: (_ roll: String, _ shot: String?, _ from: CGRect) -> Void
    let close: () -> Void

    @Environment(DecisionManager.self) private var decisions
    @State private var showingTrash = false
    @State private var showingSettings = false
    @State private var months: [Month]
    @State private var position: ScrollPosition

    struct Month: Identifiable, Equatable {
        let id: String
        let start: Date
        /// 첫 주의 빈칸은 nil
        let days: [Date?]
    }

    init(model: FeedModel, focus: String?, hidden: String?, onLand: @escaping (CGRect) -> Void,
         open: @escaping (_ roll: String, _ shot: String?, _ from: CGRect) -> Void, close: @escaping () -> Void) {
        self.model = model
        self.focus = focus
        self.hidden = hidden
        self.onLand = onLand
        self.open = open
        self.close = close
        let months = Self.months(model.index)
        _months = State(initialValue: months)
        let day = model.index.rolls[focus ?? ""]?.day ?? months.last?.start ?? .now
        let month = Self.id(of: day)
        // 마지막 달을 가운데에 맞추면 아직 그리지 않은 달의 높이를 짐작하다 한참 위에서 멈춘다.
        // 한 화면에 다 들어가는 달력을 끝에 맞추면 아래로 밀려 내려온다.
        let rows = months.reduce(0) { $0 + 1 + ($1.days.count + 6) / 7 }
        _position = State(initialValue: rows <= 6 ? ScrollPosition(edge: .top)
            : month == months.last?.id ? ScrollPosition(edge: .bottom) : ScrollPosition(id: month, anchor: .center))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 30) {
                    ForEach(months) { month in
                        MonthView(month: month, model: model, current: model.rollID, hidden: hidden,
                                  focus: focus, onLand: onLand, open: open)
                            .padding(.horizontal, 10)
                    }
                }
                .scrollTargetLayout()
                .padding(.top, 12)
                .padding(.bottom, 96)
            }
            .scrollPosition($position, anchor: .center)
            .scrollEdgeEffectStyle(.hard, for: .top)
            .onChange(of: model.index.days) { _, _ in months = Self.months(model.index) }
            .background(Color.canvas)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("common.close", systemImage: "xmark", action: close)
                        .disabled(model.isFinished && model.page == nil)
                }
                if MorePhotosButton.isNeeded {
                    ToolbarItem(placement: .topBarTrailing) { MorePhotosButton() }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("tab.settings", systemImage: "gearshape") { showingSettings = true }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) { shelf }
        }
        .tint(.primary)
        .sheet(isPresented: $showingTrash) { TrashView() }
        .sheet(isPresented: $showingSettings) { SettingsView() }
        .accessibilityAction(.escape, close)
    }

    private var shelf: some View {
        HStack(spacing: 0) {
            if let past = model.anniversary, let cover = model.index.rolls[past.id].flatMap(model.cover) {
                Button { open(past.id, nil, .zero) } label: {
                    VStack(spacing: 3) {
                        ShotImage(id: cover.id, size: .strip, fill: true)
                            .frame(width: 24, height: 24)
                            .clipShape(.rect(cornerRadius: 5))
                        Text(yearsAgo(past.years)).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            roll(Roll.screenshotsID, "sort.screenshots", "iphone")
            roll(Roll.videosID, "media.videos", "play.rectangle")
            item("tab.trash", "trash", count: decisions.trashedIDs.count) { showingTrash = true }
        }
        .padding(.horizontal, 6)
        .glassEffect(.regular.interactive(), in: Capsule())
        .padding(.horizontal, 22)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func roll(_ id: String, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        if let roll = model.index.rolls[id] {
            item(title, symbol, count: model.remaining(in: roll)) {
                open(id, nil, .zero)
            }
        }
    }

    private func item(_ title: LocalizedStringKey, _ symbol: String, count: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: symbol).font(.body.weight(.medium))
                    if count > 0 { Text(count, format: .number).font(.subheadline.weight(.semibold).monospacedDigit()) }
                }
                Text(title).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

private struct MonthView: View {
    let month: CalendarView.Month
    let model: FeedModel
    let current: String?
    let hidden: String?
    let focus: String?
    let onLand: (CGRect) -> Void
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
                                current: id == current, hidden: id == hidden,
                                onLand: id == focus ? onLand : nil, open: open)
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
    let hidden: Bool
    let onLand: ((CGRect) -> Void)?
    let open: (String, String?, CGRect) -> Void
    @State private var frame = CGRect.zero

    var body: some View {
        let number = Calendar.current.component(.day, from: day)
        if let roll {
            let cover = model.cover(of: roll)
            let total = roll.takes.reduce(0) { $0 + $1.shots.count }
            let left = model.remaining(in: roll)
            let done = total == 0 ? 1 : CGFloat(total - left) / CGFloat(total)
            Button { open(roll.id, nil, frame) } label: {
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
                    .opacity(hidden ? 0 : 1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(cover == nil)
            .zIndex(current ? 1 : 0)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                frame = $0
                onLand?($0)
            }
            .accessibilityLabel(Text(day, format: .dateTime.month().day()))
            .accessibilityValue(left == 0 ? String(localized: "sort.finished") : photoCount(left))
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

func photoCount(_ count: Int) -> String {
    String(format: String(localized: "common.photoCount"), count)
}
