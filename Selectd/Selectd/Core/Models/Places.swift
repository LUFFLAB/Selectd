import Foundation

/// 사진을 찍은 자리
nonisolated struct Spot: Hashable, Sendable, Codable {
    struct Cell: Hashable, Sendable {
        let x: Int
        let y: Int
    }

    let latitude: Double
    let longitude: Double

    func cell(_ degrees: Double) -> Cell {
        Cell(x: Int((longitude / degrees).rounded(.down)), y: Int((latitude / degrees).rounded(.down)))
    }

    func meters(to other: Spot) -> Double {
        let radians = Double.pi / 180
        let (a, b) = (latitude * radians, other.latitude * radians)
        let (dy, dx) = (b - a, (other.longitude - longitude) * radians)
        let h = pow(sin(dy / 2), 2) + cos(a) * cos(b) * pow(sin(dx / 2), 2)
        return 12_742_000 * asin(min(1, sqrt(h)))
    }

    static func middle(of spots: [Spot]) -> Spot {
        let count = Double(max(1, spots.count))
        return Spot(latitude: spots.reduce(0) { $0 + $1.latitude } / count,
                    longitude: spots.reduce(0) { $0 + $1.longitude } / count)
    }
}

/// 한곳에서 찍은 사진. 여행이면 날짜가 있다.
nonisolated struct Outing: Identifiable, Equatable, Sendable {
    static let away = 60_000.0
    static let pause: TimeInterval = 3 * 86_400
    static let fewest = 8
    static let mostPlaces = 12

    let id: String
    let spot: Spot
    let dates: ClosedRange<Date>?
    let shots: [Shot]

    /// 촬영 순서대로 받은 사진에서 생활권을 벗어나 찍은 묶음을 찾는다. 이사했을 수 있어 생활권은 해마다 따로 본다.
    static func trips(in shots: [Shot], calendar: Calendar = .current) -> [Outing] {
        let located = shots.filter { $0.spot != nil && $0.date != nil }
        let homes = homes(located, calendar: calendar)
        var trips: [Outing] = []
        var run: [Shot] = []
        func close() {
            defer { run = [] }
            guard run.count >= fewest, let first = run.first?.date, let last = run.last?.date else { return }
            trips.append(Outing(id: "trip-\(Int(first.timeIntervalSince1970))", spot: center(of: run), dates: first...last, shots: run))
        }
        for shot in located {
            guard let spot = shot.spot, let date = shot.date,
                  let home = homes[calendar.component(.year, from: date)] else { continue }
            guard home.meters(to: spot) > away else {
                close()
                continue
            }
            if let last = run.last?.date, date.timeIntervalSince(last) > pause { close() }
            run.append(shot)
        }
        close()
        return trips.reversed()
    }

    /// 여러 날 찍은 칸이 그해의 생활권이다. 며칠 치뿐이면 여행인지 알 수 없으므로 정하지 않는다.
    private static func homes(_ shots: [Shot], calendar: Calendar) -> [Int: Spot] {
        var days: [Int: [Spot.Cell: Set<Int>]] = [:]
        var members: [Spot.Cell: [Spot]] = [:]
        for shot in shots {
            guard let spot = shot.spot, let date = shot.date else { continue }
            let parts = calendar.dateComponents([.year, .dayOfYear], from: date)
            let cell = spot.cell(0.1)
            days[parts.year ?? 0, default: [:]][cell, default: []].insert(parts.dayOfYear ?? 0)
            members[cell, default: []].append(spot)
        }
        var overall: [Spot.Cell: Int] = [:]
        for cells in days.values { for (cell, seen) in cells { overall[cell, default: 0] += seen.count } }
        func home(_ counts: [Spot.Cell: Int]) -> Spot? {
            guard let best = counts.max(by: { ($0.value, $1.key.x, $1.key.y) < ($1.value, $0.key.x, $0.key.y) }), best.value >= 4 else { return nil }
            return members[best.key].map(Spot.middle)
        }
        let fallback = home(overall)
        return days.compactMapValues { home($0.mapValues(\.count)) ?? fallback }
    }

    /// 사진이 가장 많이 모인 칸의 가운데. 두 도시를 다닌 여행도 바다 한가운데로 잡히지 않는다.
    private static func center(of shots: [Shot]) -> Spot { busiest(shots, 0.1) ?? Spot.middle(of: []) }

    /// 하루 가운데 가장 많이 찍은 동네. 위치를 남긴 사진이 없으면 nil
    static func neighborhood(of shots: [Shot]) -> Spot? { busiest(shots, 0.02) }

    private static func busiest(_ shots: [Shot], _ degrees: Double) -> Spot? {
        let cells = Dictionary(grouping: shots.compactMap(\.spot)) { $0.cell(degrees) }
        return cells.max { ($0.value.count, $1.key.x, $1.key.y) < ($1.value.count, $0.key.x, $0.key.y) }.map { Spot.middle(of: $0.value) }
    }

    /// 여행이 아닌 날 자주 찍은 곳. 사진이 많은 칸부터 이웃한 칸을 묶는다.
    static func places(in shots: [Shot], except trips: [Outing]) -> [Outing] {
        let gone = Set(trips.flatMap { $0.shots.map(\.id) })
        var cells = Dictionary(grouping: shots.filter { $0.spot != nil && !gone.contains($0.id) }) { $0.spot!.cell(0.02) }
        var places: [Outing] = []
        for (cell, seed) in cells.sorted(by: { ($0.value.count, $1.key.x, $1.key.y) > ($1.value.count, $0.key.x, $0.key.y) }) {
            guard places.count < mostPlaces, cells[cell] != nil else { continue }
            var members: [Shot] = []
            for y in -1...1 {
                for x in -1...1 { members += cells.removeValue(forKey: Spot.Cell(x: cell.x + x, y: cell.y + y)) ?? [] }
            }
            guard members.count >= fewest else { continue }
            members.sort(by: Shot.earlier)
            places.append(Outing(id: "place-\(cell.x)_\(cell.y)", spot: Spot.middle(of: seed.compactMap(\.spot)), dates: nil, shots: members))
        }
        return places
    }
}
