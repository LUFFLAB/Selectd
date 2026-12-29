import Foundation
import Photos

nonisolated struct Shot: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case photo, screenshot, video }

    let id: String
    let date: Date?
    var kind = Kind.photo
    var aspect: Double = 0.75
    var spot: Spot?

    init(id: String, date: Date?, kind: Kind = .photo, aspect: Double = 0.75, spot: Spot? = nil) {
        self.id = id
        self.date = date
        self.kind = kind
        self.aspect = aspect
        self.spot = spot
    }

    init(_ asset: PHAsset) {
        id = asset.localIdentifier
        date = asset.creationDate
        kind = asset.mediaType == .video ? .video
            : asset.mediaSubtypes.contains(.photoScreenshot) ? .screenshot : .photo
        aspect = asset.pixelHeight > 0 ? Double(asset.pixelWidth) / Double(asset.pixelHeight) : 0.75
        spot = asset.location.map { Spot(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
    }

    static func earlier(_ a: Shot, _ b: Shot) -> Bool {
        let (x, y) = (a.date ?? .distantPast, b.date ?? .distantPast)
        return x == y ? a.id < b.id : x < y
    }
}

/// 12초 안에 이어 찍은 사진. 사용자가 열 때만 함께 펼친다.
nonisolated struct Take: Identifiable, Equatable, Sendable {
    static let gap: TimeInterval = 12
    static let capacity = 30
    static let screenshots = 9

    let shots: [Shot]
    var id: String { shots[0].id }

    /// 촬영 순서대로 받은 사진을 장면으로 나눈다. 영상은 홀로, 스크린샷은 모아서 뒤에 둔다.
    static func split(_ shots: [Shot]) -> [Take] {
        var takes: [Take] = []
        var run: [Shot] = []
        func close() {
            if !run.isEmpty { takes.append(Take(shots: run)) }
            run = []
        }
        for shot in shots where shot.kind != .screenshot {
            if shot.kind == .video {
                close()
                takes.append(Take(shots: [shot]))
                continue
            }
            if let last = run.last?.date, let date = shot.date,
               date.timeIntervalSince(last) <= gap, run.count < capacity {
                run.append(shot)
            } else {
                close()
                run = [shot]
            }
        }
        close()
        return takes + chunks(of: shots.filter { $0.kind == .screenshot })
    }

    static func chunks(of shots: [Shot]) -> [Take] {
        stride(from: 0, to: shots.count, by: screenshots).map {
            Take(shots: Array(shots[$0..<min(shots.count, $0 + screenshots)]))
        }
    }
}

/// 하루 동안 찍은 사진, 또는 홈에서 권하는 묶음 하나
nonisolated struct Roll: Identifiable, Equatable, Sendable {
    static let screenshotsID = "screenshots"
    static let largeID = "large"
    static let videosID = "videos"
    static let undatedID = "undated"

    let id: String
    let day: Date?
    let takes: [Take]
    let shots: [Shot]

    init(id: String, day: Date?, takes: [Take]) {
        self.id = id
        self.day = day
        self.takes = takes
        shots = takes.flatMap(\.shots)
    }

    /// 날짜는 다음 날로 이어지고, 홈에서 고른 묶음은 거기서 끝난다.
    var isDay: Bool { day != nil || id == Self.undatedID }
    var isVideoCollection: Bool { id == Self.largeID || id == Self.videosID }

    static func totalBytes(for ids: some Sequence<String>, sizes: [String: Int64]) -> Int64? {
        var total: Int64 = 0
        for id in ids {
            guard let bytes = sizes[id], bytes > 0 else { return nil }
            total += bytes
        }
        return total > 0 ? total : nil
    }

    static func key(for day: DateComponents) -> String {
        String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }
}

nonisolated struct RollIndex: Sendable {
    private(set) var rolls: [String: Roll] = [:]
    /// 최근 날짜부터
    private(set) var days: [String] = []
    /// 최근 여행부터
    private(set) var trips: [Outing] = []
    /// 사진이 많은 곳부터
    private(set) var places: [Outing] = []
    /// 올해를 뺀 최근 연도부터
    private(set) var years: [Int] = []

    private var byID: [String: Shot] = [:]

    func shot(_ id: String) -> Shot? { byID[id] }

    static func yearID(_ year: Int) -> String { "year-\(year)" }

    init() {}

    /// sizes는 용량을 아는 동영상만 담는다.
    init(_ shots: [Shot], sizes: [String: Int64] = [:], today: Date = .now, calendar: Calendar = .current) {
        byID = Dictionary(shots.map { ($0.id, $0) }) { first, _ in first }
        var byDay: [Date: [Shot]] = [:]
        var undated: [Shot] = []
        var span: DateInterval?
        for shot in shots {
            guard let date = shot.date else {
                undated.append(shot)
                continue
            }
            // 이어진 사진은 대개 같은 날이라 달력 계산을 아낀다.
            if span == nil || date < span!.start || date >= span!.end {
                span = calendar.dateInterval(of: .day, for: date)
            }
            byDay[span?.start ?? date, default: []].append(shot)
        }
        for (day, members) in byDay {
            let id = Roll.key(for: calendar.dateComponents([.year, .month, .day], from: day))
            rolls[id] = Roll(id: id, day: day, takes: Take.split(members.sorted(by: Shot.earlier)))
        }
        days = byDay.keys.sorted(by: >).map {
            Roll.key(for: calendar.dateComponents([.year, .month, .day], from: $0))
        }
        if !undated.isEmpty {
            rolls[Roll.undatedID] = Roll(id: Roll.undatedID, day: nil, takes: Take.split(undated))
            days.append(Roll.undatedID)
        }
        let old = shots.sorted(by: Shot.earlier)
        let screenshots = old.filter { $0.kind == .screenshot }
        if !screenshots.isEmpty {
            rolls[Roll.screenshotsID] = Roll(id: Roll.screenshotsID, day: nil, takes: Take.chunks(of: screenshots))
        }
        let videos = shots.filter { $0.kind == .video }
            .sorted { (sizes[$0.id] ?? 0, $1.id) > (sizes[$1.id] ?? 0, $0.id) }
            .map { Take(shots: [$0]) }
        if !videos.isEmpty {
            rolls[Roll.videosID] = Roll(id: Roll.videosID, day: nil, takes: videos)
            let large = videos.prefix { sizes[$0.id, default: 0] >= Self.large }
            if !large.isEmpty {
                rolls[Roll.largeID] = Roll(id: Roll.largeID, day: nil, takes: Array(large))
            }
        }
        let taken = old.filter { $0.kind != .screenshot }
        trips = Outing.trips(in: taken, calendar: calendar)
        places = Outing.places(in: taken, except: trips)
        for outing in trips + places {
            rolls[outing.id] = Roll(id: outing.id, day: nil, takes: Take.split(outing.shots))
        }
        let present = calendar.component(.year, from: today)
        var byYear: [Int: [Shot]] = [:]
        for (day, members) in byDay { byYear[calendar.component(.year, from: day), default: []] += members }
        for (year, members) in byYear where year < present {
            let photos = members.filter { $0.kind != .screenshot }.sorted(by: Shot.earlier)
            guard !photos.isEmpty else { continue }
            rolls[Self.yearID(year)] = Roll(id: Self.yearID(year), day: nil, takes: Take.split(photos))
            years.append(year)
        }
        years.sort(by: >)
    }

    /// 용량이 크다고 권할 동영상
    static let large: Int64 = 50_000_000

    /// 하던 날, 지난해들의 오늘, 최근 날짜 순서. 매일 섞지 않는다.
    func order(resuming current: String?, today: Date = .now, calendar: Calendar = .current) -> [String] {
        let now = calendar.dateComponents([.year, .month, .day], from: today)
        let suffix = String(format: "-%02d-%02d", now.month ?? 0, now.day ?? 0)
        let thisYear = Roll.key(for: now)
        var seen = Set<String>()
        let first = current.map { rolls[$0] == nil ? [] : [$0] } ?? []
        return (first + days.filter { $0 != thisYear && $0.hasSuffix(suffix) } + days)
            .filter { seen.insert($0).inserted }
    }

    func yearsAgo(_ id: String, today: Date = .now, calendar: Calendar = .current) -> Int? {
        guard let day = rolls[id]?.day else { return nil }
        let then = calendar.dateComponents([.year, .month, .day], from: day)
        let now = calendar.dateComponents([.year, .month, .day], from: today)
        guard then.month == now.month, then.day == now.day,
              let past = then.year, let present = now.year, present > past else { return nil }
        return present - past
    }
}
