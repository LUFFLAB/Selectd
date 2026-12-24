import Foundation

/// 남은 사진만으로 고른 묶음. 다 정한 묶음은 다시 권하지 않는다.
@MainActor
struct HomePicks {
    enum Target {
        case deck(roll: String, shot: String?)
        case page(MainView.Route)
    }

    struct Pick: Identifiable {
        let id: String
        var covers: [Shot]
        var kicker = ""
        var title = ""
        var detail = ""
        /// 남은 사진. 밑에 사진 수와 동영상 수로 적는다.
        var shots: [Shot] = []
        var target: Target
    }

    var banners: [Pick] = []
    var tiles: [Pick] = []
    var clips: [Pick] = []
    var trips: [Pick] = []
    var places: [Pick] = []
    var years: [Pick] = []
    var recent: [Pick] = []

    init() {}

    init(model: FeedModel, photos: PhotoLibraryService, names: PlaceNames) {
        let index = model.index
        func pending(_ id: String) -> [Shot] { index.rolls[id]?.shots.filter(model.isPending) ?? [] }
        func deck(_ id: String, title: String, dates: String? = nil, covers: Int = 1) -> Pick? {
            let shots = pending(id)
            guard !shots.isEmpty else { return nil }
            return Pick(id: id, covers: Self.spread(shots, covers), title: title, detail: dates ?? "", shots: shots,
                        target: .deck(roll: id, shot: shots[0].id))
        }
        /// 하루는 가장 많이 찍은 동네와 함께 보여 준다. 정리하는 동안 이름이 바뀌지 않게 그날 전체를 본다.
        func day(_ roll: Roll, covers: Int = 1) -> Pick? {
            deck(roll.id, title: rollTitle(roll, in: index, names: names), dates: Self.spot(of: roll).flatMap(names.area), covers: covers)
        }

        trips = index.trips.compactMap { trip in
            let dates = trip.dates.map(spanTitle)
            guard let name = names.city(trip.spot) else { return deck(trip.id, title: dates ?? "", covers: 3) }
            return deck(trip.id, title: name, dates: dates, covers: 3)
        }
        // 이름을 모르는 장소는 어디인지 알 수 없어 보여 주지 않는다.
        places = index.places.compactMap { place in
            names.area(place.spot).flatMap { deck(place.id, title: $0, dates: place.shots.first?.date.flatMap { first in place.shots.last?.date.map { monthsTitle(first...$0) } }, covers: 3) }
        }
        years = index.years.compactMap { deck(RollIndex.yearID($0), title: yearTitle($0)) }

        let large = pending(Roll.largeID)
        clips = large.prefix(12).map { shot in
            Pick(id: shot.id, covers: [shot], title: (photos.sizes[shot.id] ?? 0).formatted(.byteCount(style: .file)),
                 detail: shot.date.map(dayTitle) ?? "", target: .deck(roll: Roll.largeID, shot: shot.id))
        }

        let alike = Self.pending(photos.lookAlikes, model: model, index: index)
        if let paused = model.paused {
            tiles.append(Pick(id: "paused", covers: [paused.shot], title: rollTitle(paused.roll, in: index, names: names),
                              shots: pending(paused.roll.id), target: .deck(roll: paused.roll.id, shot: paused.shot.id)))
        }
        if let most = alike.first {
            tiles.append(Pick(id: "alike", covers: most, title: String(localized: "home.lookAlikes"),
                              shots: alike.flatMap { $0 }, target: .page(.lookAlikes)))
        }
        if let first = large.first {
            let bytes = large.reduce(0) { $0 + (photos.sizes[$1.id] ?? 0) }
            tiles.append(Pick(id: Roll.largeID, covers: [first], title: String(localized: "home.large"),
                              detail: bytes.formatted(.byteCount(style: .file)), target: .page(.grid(Roll.largeID))))
        }
        let screenshots = pending(Roll.screenshotsID)
        if let first = screenshots.first {
            tiles.append(Pick(id: Roll.screenshotsID, covers: [first], title: String(localized: "sort.screenshots"),
                              shots: screenshots, target: .page(.grid(Roll.screenshotsID))))
        }

        // 하던 묶음은 맨 앞에 한 번만 놓는다.
        if let paused = model.paused { tiles.removeAll { $0.id == paused.roll.id } }

        if let most = alike.first, most.count > 2 {
            banners.append(Pick(id: "alike", covers: Self.spread(most, 3), kicker: String(localized: "home.lookAlikes"), title: most[0].date.map(dayTitle) ?? "",
                                shots: most, target: .page(.lookAlikes)))
        }
        if let first = large.first {
            let bytes = large.reduce(0) { $0 + (photos.sizes[$1.id] ?? 0) }
            banners.append(Pick(id: Roll.largeID, covers: large.count > 2 ? Array(large.prefix(3)) : [first], kicker: String(localized: "home.large"),
                                title: bytes.formatted(.byteCount(style: .file)), shots: large,
                                target: .page(.grid(Roll.largeID))))
        }
        if var trip = trips.first {
            trip.kicker = String(localized: "home.trips")
            banners.append(trip)
        }
        let busiest = index.days.map { ($0, model.index.rolls[$0].map(model.remaining(in:)) ?? 0) }.max { $0.1 < $1.1 }
        if let busiest, busiest.1 >= 20, let roll = index.rolls[busiest.0], var pick = day(roll, covers: 3) {
            pick.kicker = String(localized: "home.busiest")
            banners.append(pick)
        }
        // 날마다 다른 추천이 맨 앞에 온다.
        if !banners.isEmpty {
            let turn = (Calendar.current.dateComponents([.day], from: .distantPast, to: .now).day ?? 0) % banners.count
            banners = Array(banners[turn...] + banners[..<turn])
        }
        if let past = model.pastToday.first, var pick = day(past.roll) {
            pick.kicker = yearsAgo(past.years)
            banners.removeAll { $0.id == pick.id }
            banners.insert(pick, at: 0)
        }
        // 하던 묶음이 맨 앞 배너면 배너에서 이어 가고, 아니면 낮은 칸에서만 이어 간다.
        if let paused = model.paused {
            if let first = banners.first, first.id == paused.roll.id, case .deck = first.target {
                banners[0].covers = [paused.shot] + first.covers.dropFirst().filter { $0.id != paused.shot.id }
                banners[0].target = .deck(roll: paused.roll.id, shot: paused.shot.id)
                tiles.removeAll { $0.id == "paused" }
            } else {
                banners.removeAll { $0.id == paused.roll.id }
            }
        }
        // 위에서 이미 권한 날은 최근 날짜에 다시 늘어놓지 않는다.
        let shown = Set(banners.map(\.id) + [model.paused?.roll.id].compactMap { $0 })
        recent = Array(index.days.lazy.filter { !shown.contains($0) }.compactMap { id in
            index.rolls[id].flatMap { day($0, covers: 3) }
        }.prefix(6))
    }

    /// 맨 처음 볼 사진과 함께, 처음부터 끝까지 고르게 고른 사진. 앞의 몇 장만 놓으면 비슷한 사진만 보여 어디인지 떠오르지 않는다.
    static func spread(_ shots: [Shot], _ count: Int) -> [Shot] {
        guard count > 1, shots.count > count else { return Array(shots.prefix(count)) }
        return (0..<count).map { shots[$0 * (shots.count - 1) / (count - 1)] }
    }

    static func spot(of roll: Roll) -> Spot? { roll.day == nil ? nil : Outing.neighborhood(of: roll.shots) }

    /// 이름을 물어볼 날. 홈에 보이는 날만 묻는다.
    var dayIDs: [String] { (banners + recent).map(\.id) }

    /// 누르면 맨 처음 보일 사진. 화면 가까이에 있는 것만 미리 받는다.
    var openers: [String] {
        (banners + clips.prefix(3) + trips.prefix(2) + places.prefix(2) + years.prefix(3) + recent).compactMap { pick in
            if case .deck(_, let shot) = pick.target { shot } else { nil }
        }
    }

    var isEmpty: Bool { banners.isEmpty && tiles.isEmpty && clips.isEmpty && trips.isEmpty && places.isEmpty && years.isEmpty && recent.isEmpty }

    /// 아직 두 장 넘게 남은 묶음만, 많이 찍은 장면부터
    static func pending(_ groups: [LookAlikes], model: FeedModel, index: RollIndex) -> [[Shot]] {
        let left = groups.compactMap { group in
            let shots = group.ids.compactMap(index.shot).filter(model.isPending)
            return shots.count > 1 ? shots : nil
        }
        return left.enumerated().sorted { ($0.element.count, $1.offset) > ($1.element.count, $0.offset) }.map(\.element)
    }
}
