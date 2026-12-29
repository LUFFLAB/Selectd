import Foundation
import Testing
@testable import PhotoCleaner

/// 테스트에서 쓰는 사진. 2026년 12월 20일 정오에서 seconds만큼 떨어진 시각에 찍었다.
nonisolated func shot(_ id: String, _ seconds: TimeInterval, _ kind: Shot.Kind = .photo) -> Shot {
    Shot(id: id, date: noon.addingTimeInterval(seconds), kind: kind)
}

nonisolated let seoul: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar
}()

nonisolated let noon = seoul.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
nonisolated let day: TimeInterval = 86_400

nonisolated func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    seoul.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}

@Suite("하루와 장면 나누기")
struct RollTests {
    @Test("연달아 찍은 30장은 한 장면이고 31번째부터 다음 장면이다")
    func burst() {
        let shots = (0..<34).map { shot("s\($0)", Double($0) * 3) }
        #expect(Take.split(shots).map(\.shots.count) == [30, 4])
    }

    @Test("간격이 12초를 넘으면 장면을 나누고 촬영 순서를 지킨다")
    func gaps() {
        let takes = Take.split([shot("a", 0), shot("b", 12), shot("c", 25), shot("d", 26)])
        #expect(takes.map { $0.shots.map(\.id) } == [["a", "b"], ["c", "d"]])
    }

    @Test("영상은 연사 사이에 있어도 홀로 두고 스크린샷은 아홉 장씩 뒤에 모은다")
    func kinds() {
        let shots = [shot("a", 0), shot("clip", 1, .video), shot("b", 2)]
            + (0..<11).map { shot("screen\($0)", 3 + Double($0), .screenshot) } + [shot("c", 4)]
        let takes = Take.split(shots)
        #expect(takes.map(\.shots.count) == [1, 1, 2, 9, 2])
        #expect(takes[1].shots[0].id == "clip")
        #expect(takes[2].shots.map(\.id) == ["b", "c"])
    }

    @Test("받은 순서와 상관없이 날짜마다 빠짐없이 한 번씩 담는다")
    func partition() {
        let shots = (0..<500).map { shot("s\($0)", -Double($0) * 5_003) }.shuffled() + [Shot(id: "undated", date: nil)]
        let index = RollIndex(shots, calendar: seoul)
        let placed = index.days.flatMap { index.rolls[$0]!.shots.map(\.id) }
        #expect(placed.count == 501)
        #expect(Set(placed) == Set(shots.map(\.id)))
        for id in index.days.dropLast() {
            let dates = index.rolls[id]!.takes.flatMap(\.shots).map { $0.date! }
            #expect(dates == dates.sorted())
            #expect(Set(dates.map { seoul.startOfDay(for: $0) }).count == 1)
        }
    }

    @Test("하던 날, 지난해들의 오늘, 최근 날짜 순서이고 다시 계산해도 바뀌지 않는다")
    func order() {
        let shots = [date(2026, 12, 23), date(2026, 12, 20), date(2025, 12, 23), date(2023, 12, 23), date(2024, 5, 1)]
            .enumerated().map { Shot(id: "\($0.offset)", date: $0.element) }
        let index = RollIndex(shots, calendar: seoul)
        let order = index.order(resuming: "2024-05-01", today: date(2026, 12, 23), calendar: seoul)
        #expect(order == ["2024-05-01", "2025-12-23", "2023-12-23", "2026-12-23", "2026-12-20"])
        #expect(order == index.order(resuming: "2024-05-01", today: date(2026, 12, 23), calendar: seoul))
        #expect(index.order(resuming: "사라진 날", today: date(2026, 12, 24), calendar: seoul).first == "2026-12-23")
        #expect(index.yearsAgo("2023-12-23", today: date(2026, 12, 23), calendar: seoul) == 3)
        #expect(index.yearsAgo("2026-12-23", today: date(2026, 12, 23), calendar: seoul) == nil)
    }

    @Test("사진이 있는 주만 달력에 보이고 요일이 어긋나지 않는다")
    @MainActor
    func calendarWeeks() {
        let index = RollIndex([Shot(id: "a", date: date(2026, 12, 1)), Shot(id: "b", date: date(2026, 12, 20)),
                               Shot(id: "c", date: date(2026, 3, 17))], calendar: seoul)
        let months = CalendarView.months(index, calendar: seoul)
        #expect(months.map(\.id) == ["2026-3", "2026-12"])
        #expect(months[1].days.count == 14)
        for (place, day) in months[1].days.enumerated() {
            guard let day else { continue }
            #expect((seoul.component(.weekday, from: day) - seoul.firstWeekday + 7) % 7 == place % 7)
        }
    }

    @Test("5만 장도 1초 안에 나눈다")
    func scale() {
        let shots = (0..<50_000).map { shot("s\($0)", -Double($0) * 1_400) }
        let clock = ContinuousClock()
        let spent = clock.measure { #expect(RollIndex(shots, calendar: seoul).days.count > 700) }
        #expect(spent < .seconds(1))
    }
}
