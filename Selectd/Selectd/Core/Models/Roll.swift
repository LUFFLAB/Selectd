import Foundation
import Photos

nonisolated struct Shot: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case photo, screenshot, video }

    let id: String
    let date: Date?
    var kind = Kind.photo
    var aspect: Double = 0.75

    init(id: String, date: Date?, kind: Kind = .photo, aspect: Double = 0.75) {
        self.id = id
        self.date = date
        self.kind = kind
        self.aspect = aspect
    }

    init(_ asset: PHAsset) {
        id = asset.localIdentifier
        date = asset.creationDate
        kind = asset.mediaType == .video ? .video
            : asset.mediaSubtypes.contains(.photoScreenshot) ? .screenshot : .photo
        aspect = asset.pixelHeight > 0 ? Double(asset.pixelWidth) / Double(asset.pixelHeight) : 0.75
    }
}

/// 한 화면에 함께 놓는 사진. 연달아 찍은 컷은 한 장면으로 묶는다.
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

/// 하루 동안 찍은 사진, 또는 스크린샷과 동영상만 모은 한 롤
nonisolated struct Roll: Identifiable, Equatable, Sendable {
    static let screenshotsID = "screenshots"
    static let videosID = "videos"
    static let undatedID = "undated"

    let id: String
    let day: Date?
    let takes: [Take]

    var isDay: Bool { day != nil }
    var shots: [Shot] { takes.flatMap(\.shots) }

    static func key(for day: DateComponents) -> String {
        String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }
}

nonisolated struct RollIndex: Sendable {
    private(set) var rolls: [String: Roll] = [:]
    /// 최근 날짜부터
    private(set) var days: [String] = []

    init() {}

    init(_ shots: [Shot], calendar: Calendar = .current) {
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
            rolls[id] = Roll(id: id, day: day, takes: Take.split(members.sorted(by: Self.earlier)))
        }
        days = byDay.keys.sorted(by: >).map {
            Roll.key(for: calendar.dateComponents([.year, .month, .day], from: $0))
        }
        if !undated.isEmpty {
            rolls[Roll.undatedID] = Roll(id: Roll.undatedID, day: nil, takes: Take.split(undated))
            days.append(Roll.undatedID)
        }
        let recent = shots.sorted { Self.earlier($1, $0) }
        let screenshots = recent.filter { $0.kind == .screenshot }
        if !screenshots.isEmpty {
            rolls[Roll.screenshotsID] = Roll(id: Roll.screenshotsID, day: nil, takes: Take.chunks(of: screenshots))
        }
        let videos = recent.filter { $0.kind == .video }
        if !videos.isEmpty {
            rolls[Roll.videosID] = Roll(id: Roll.videosID, day: nil, takes: videos.map { Take(shots: [$0]) })
        }
    }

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

    private static func earlier(_ a: Shot, _ b: Shot) -> Bool {
        let (x, y) = (a.date ?? .distantPast, b.date ?? .distantPast)
        return x == y ? a.id < b.id : x < y
    }
}
