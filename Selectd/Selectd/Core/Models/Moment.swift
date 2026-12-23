import Foundation

nonisolated struct Moment: Identifiable, Sendable, Equatable {
    struct Shot: Sendable {
        let id: String
        let date: Date?
        let screenshot: Bool
    }

    static let capacity = 12

    static func sections(for size: Int) -> [Range<Int>] {
        guard size > 0 else { return [] }
        let count = (size + capacity - 1) / capacity
        return (0..<count).map { index in
            (size * index / count)..<(size * (index + 1) / count)
        }
    }

    let ids: [String]
    let month: Date?
    let start: Date?
    let end: Date?
    let screenshot: Bool

    var id: String { ids[0] }

    static func plan(_ shots: [Shot], calendar: Calendar = .current) -> [Self] {
        struct Bucket: Hashable {
            let month: Date?
            let screenshot: Bool
        }
        let buckets = Dictionary(grouping: shots) { shot in
            Bucket(month: shot.date.flatMap { calendar.dateInterval(of: .month, for: $0)?.start },
                   screenshot: shot.screenshot)
        }
        var result = [Self]()
        for (bucket, shots) in buckets {
            let sorted = shots.sorted { a, b in
                if a.date == b.date { return a.id < b.id }
                return (a.date ?? .distantPast) > (b.date ?? .distantPast)
            }
            func split(_ event: [Shot]) {
                for range in sections(for: event.count) {
                    let part = event[range]
                    result.append(Self(ids: part.map(\.id), month: bucket.month,
                                       start: part.last?.date, end: part.first?.date, screenshot: bucket.screenshot))
                }
            }

            var event = [Shot]()
            var loose = [Shot]()
            func finishEvent() {
                if event.count < 3 { loose.append(contentsOf: event) }
                else { split(event) }
                event.removeAll(keepingCapacity: true)
            }
            for shot in sorted {
                if let previous = event.last?.date, let date = shot.date,
                   previous.timeIntervalSince(date) > 45 * 60 || !calendar.isDate(previous, inSameDayAs: date) {
                    finishEvent()
                }
                event.append(shot)
            }
            finishEvent()
            split(loose)
        }
        return result.sorted { a, b in
            if a.end == b.end { return a.id < b.id }
            return (a.end ?? .distantPast) > (b.end ?? .distantPast)
        }
    }
}
