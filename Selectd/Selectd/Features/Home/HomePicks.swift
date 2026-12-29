import Foundation

enum SceneSource: Hashable {
    case similar, series

    var title: String { String(localized: self == .similar ? "home.lookAlikes" : "home.series") }

    @MainActor
    func groups(in model: FeedModel, matches: [LookAlikes]) -> [[Shot]] {
        let index = model.index
        let groups: [[Shot]]
        switch self {
        case .similar:
            groups = matches.map { $0.ids.compactMap(index.shot).filter(model.isPending) }
        case .series:
            groups = index.days.flatMap { day -> [[Shot]] in
                guard let roll = index.rolls[day] else { return [] }
                return roll.takes.compactMap { take in
                    guard take.shots.count > 1, take.shots.first?.kind == .photo else { return nil }
                    return take.shots.filter(model.isPending)
                }
            }
        }
        return groups.filter { $0.count > 1 }.sorted { $0.count > $1.count }
    }
}

@MainActor
struct HomePicks {
    struct Group: Identifiable {
        let id: MainView.Route
        let title: String
        let covers: [Shot]
        let shots: [Shot]
        var bytes: Int64?
        var sceneCount: Int?
    }

    struct Pick: Identifiable {
        let id: String
        let title: String
        let covers: [Shot]
        let shots: [Shot]
        var detail: String?
        var highlight: String?
    }

    enum Spotlight: Identifiable {
        enum ID: Hashable { case photos, videos, screenshots, roll(String) }

        case group(Group), day(Pick), trip(Pick)

        var id: ID {
            switch self {
            case .group(let group):
                switch group.id {
                case .scenes: .photos
                case .grid(Roll.screenshotsID): .screenshots
                case .grid: .videos
                }
            case .day(let pick), .trip(let pick): .roll(pick.id)
            }
        }
    }

    private(set) var spotlights: [Spotlight] = []
    private(set) var shelfDays: [Pick] = []
    private(set) var shelfTrips: [Pick] = []
    private(set) var groups: [Group] = []
    private(set) var resume: Pick?
    private(set) var days: [Pick] = []
    private(set) var trips: [Pick] = []
    private(set) var places: [Pick] = []
    private(set) var years: [Pick] = []

    init() {}

    init(model: FeedModel, names: PlaceNames, sizes: [String: Int64], matches: [LookAlikes]) {
        let index = model.index
        let paused = model.paused
        func pending(_ id: String) -> [Shot] { index.rolls[id]?.shots.filter(model.isPending) ?? [] }

        if let paused {
            resume = Pick(id: paused.roll.id, title: rollTitle(paused.roll, in: index, names: names),
                          covers: [paused.shot], shots: pending(paused.roll.id), detail: Self.spot(of: paused.roll).flatMap(names.area))
        }

        for source in [SceneSource.similar, .series] {
            let scenes = source.groups(in: model, matches: matches)
            guard let first = scenes.first else { continue }
            groups.append(Group(id: .scenes(source), title: source.title, covers: Self.spread(first, 3),
                                shots: scenes.flatMap { $0 }, sceneCount: scenes.count))
            break
        }

        let large = pending(Roll.largeID)
        let videoID = large.isEmpty ? Roll.videosID : Roll.largeID
        let videos = large.isEmpty ? pending(Roll.videosID) : large
        if !videos.isEmpty, paused?.roll.id != Roll.videosID, paused?.roll.id != Roll.largeID {
            groups.append(Group(id: .grid(videoID), title: String(localized: large.isEmpty ? "home.videos" : "home.large"),
                                covers: Array(videos.prefix(3)), shots: videos, bytes: Roll.totalBytes(for: videos.lazy.map(\.id), sizes: sizes)))
        }
        let screenshots = pending(Roll.screenshotsID)
        if !screenshots.isEmpty, paused?.roll.id != Roll.screenshotsID {
            groups.append(Group(id: .grid(Roll.screenshotsID), title: String(localized: "sort.screenshots"),
                                covers: Array(screenshots.suffix(3).reversed()), shots: screenshots))
        }

        func pick(_ id: String, title: @autoclosure () -> String, detail: String? = nil, covers: Int = 3) -> Pick? {
            guard id != paused?.roll.id else { return nil }
            let shots = pending(id)
            guard !shots.isEmpty else { return nil }
            return Pick(id: id, title: title(), covers: Self.spread(shots, covers), shots: shots, detail: detail)
        }

        let past = model.pastToday.first
        let busiest = index.days.compactMap { index.rolls[$0] }.filter { $0.day != nil && $0.shots.count >= 20 }
            .map { ($0.id, model.remaining(in: $0)) }.filter { $0.1 >= 20 }.max { $0.1 < $1.1 }
        let highlights = [past?.roll.id, busiest?.0].compactMap { $0 }
        for id in highlights + index.days {
            guard !days.contains(where: { $0.id == id }), let roll = index.rolls[id],
                  var day = pick(id, title: rollTitle(roll, in: index, names: names), covers: roll.takes.count == 1 ? 1 : 3) else { continue }
            day.detail = Self.spot(of: roll).flatMap(names.area)
            if let past, id == past.roll.id { day.highlight = yearsAgo(past.years) }
            else if id == busiest?.0 { day.highlight = String(localized: "home.busiest") }
            days.append(day)
            if days.count == 8 { break }
        }

        trips = index.trips.compactMap { trip in
            let dates = trip.dates.map(spanTitle)
            guard let name = names.city(trip.spot) else { return pick(trip.id, title: dates ?? "") }
            return pick(trip.id, title: name, detail: dates)
        }
        places = index.places.compactMap { place in
            guard let name = names.area(place.spot) else { return nil }
            let dates = place.shots.first?.date.flatMap { first in place.shots.last?.date.map { monthsTitle(first...$0) } }
            return pick(place.id, title: name, detail: dates)
        }
        years = index.years.compactMap { pick(RollIndex.yearID($0), title: yearTitle($0), covers: 1) }

        let featured = groups.map(Spotlight.group) + days.filter { $0.highlight != nil }.map(Spotlight.day)
        spotlights = Array((featured + trips.prefix(1).map(Spotlight.trip)).prefix(5))
        let promoted = Set(spotlights.map(\.id))
        shelfDays = days.filter { !promoted.contains(.roll($0.id)) }
        shelfTrips = trips.filter { !promoted.contains(.roll($0.id)) }
    }

    func page(keeping id: Spotlight.ID?, from previous: HomePicks) -> Spotlight.ID? {
        guard !spotlights.isEmpty else { return nil }
        if let id, spotlights.contains(where: { $0.id == id }) { return id }
        let index = previous.spotlights.firstIndex { $0.id == id } ?? 0
        return spotlights[min(index, spotlights.count - 1)].id
    }

    static func spread(_ shots: [Shot], _ count: Int) -> [Shot] {
        guard count > 1, shots.count > count else { return Array(shots.prefix(count)) }
        return (0..<count).map { shots[$0 * (shots.count - 1) / (count - 1)] }
    }

    static func spot(of roll: Roll) -> Spot? { roll.day == nil ? nil : Outing.neighborhood(of: roll.shots) }

    var dayIDs: [String] { days.map(\.id) + [resume?.id].compactMap { $0 } }

    var openers: [String] {
        let near = Array(days.prefix(3)) + trips.prefix(2) + places.prefix(2) + years.prefix(3)
        return near.compactMap { $0.covers.first?.id }
    }

    var isEmpty: Bool { resume == nil && days.isEmpty && groups.isEmpty }
}
