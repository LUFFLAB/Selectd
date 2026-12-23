import Photos

private extension IndexSet {
    func nextPending(after index: Int, count: Int) -> Int? {
        guard index >= 0, index < count else { return nil }
        if let next = ((index + 1)..<count).first(where: { !contains($0) }) { return next }
        return (0..<index).first { !contains($0) }
    }

    func previousPending(before index: Int) -> Int? {
        guard index > 0, count(in: 0..<index) < index else { return nil }
        return (0..<index).last { !contains($0) }
    }
}

enum StoryTap {
    case previous
    case keepAndAdvance
}

// Photos and clips share the same travel history. Only explicit swipes and edits
// consume the limited undo stack in DecisionManager.
struct StoryProgress {
    private(set) var reviewed = IndexSet()
    private var past = [Int]()
    private var future = [Int]()

    var canGoBack: Bool { !past.isEmpty }

    func next(after index: Int, count: Int) -> Int? {
        future.last ?? reviewed.nextPending(after: index, count: count)
    }

    func previous(before index: Int) -> Int? {
        past.last ?? reviewed.previousPending(before: index)
    }

    mutating func tap(_ action: StoryTap, at index: Int, id: String?, count: Int,
                      decisions: DecisionManager) -> Int? {
        switch action {
        case .keepAndAdvance:
            guard index < count, let id, decisions.keepOnTap(id) else { return nil }
            past.append(index)
            return advanceAfterDecision(at: index, count: count)
        case .previous:
            guard let target = past.popLast() ?? reviewed.previousPending(before: index) else { return nil }
            if index < count { future.append(index) }
            return target
        }
    }

    mutating func advanceAfterDecision(at index: Int, count: Int) -> Int {
        reviewed.insert(index)
        return future.popLast() ?? reviewed.nextPending(after: index, count: count) ?? count
    }

    mutating func recordSelection(_ indices: [Int]) {
        reviewed.formUnion(IndexSet(indices))
        jump()
    }

    mutating func restore(_ index: Int, to decision: PhotoDecision) {
        if decision != .kept { reviewed.remove(index) }
        jump()
    }

    mutating func jump() {
        future.removeAll()
    }

    mutating func regroup(using indices: [Int: Int]) {
        reviewed = IndexSet(indices.values)
        past = past.compactMap { indices[$0] }
        jump()
    }
}

struct ReviewBatch: Identifiable {
    let id = UUID()
    let assets: [PHAsset]
    let title: String
    var momentID: String?
}

struct ComparisonBatch: Identifiable {
    let id = UUID()
    let groups: [SimilarPhotoGroup]
    let assets: [String: PHAsset]
}

struct ReviewSession: Identifiable {
    let id = UUID()
    private let source: Source
    private enum Source {
        case moments(ArraySlice<PendingMoment>)
        case photos([PHAsset], title: String)
    }

    init(moments: ArraySlice<PendingMoment>) {
        source = .moments(moments)
    }

    init(photos: [PHAsset], title: String) {
        source = .photos(photos, title: title)
    }

    var collectionCount: Int? {
        guard case .photos(let photos, _) = source else { return nil }
        return photos.count
    }

    func batch(at index: Int) -> ReviewBatch? {
        switch source {
        case .moments(let moments):
            guard index < moments.count else { return nil }
            let moment = moments[moments.startIndex + index]
            return ReviewBatch(assets: moment.assets, title: moment.title, momentID: moment.id)
        case .photos(let photos, let title):
            let start = index * Moment.capacity
            guard start < photos.count else { return nil }
            return ReviewBatch(assets: Array(photos[start...].prefix(Moment.capacity)), title: title)
        }
    }
}

nonisolated struct PendingMoment: Identifiable, Sendable {
    let source: Moment
    let assets: [PHAsset]

    var id: String { source.id }
    let inProgress: Bool
    var title: String {
        guard let start = source.start, let end = source.end else { return String(localized: "sort.recent") }
        let calendar = Calendar.current
        let style = calendar.isDate(start, equalTo: .now, toGranularity: .year)
            ? start.formatted(.dateTime.month().day()) : start.formatted(.dateTime.year().month().day())
        if calendar.isDate(start, inSameDayAs: end) { return style }
        return style + " – " + end.formatted(.dateTime.day())
    }
    var time: String {
        guard let start = source.start, let end = source.end else { return "" }
        if !Calendar.current.isDate(start, inSameDayAs: end) { return "" }
        let first = start.formatted(date: .omitted, time: .shortened)
        let last = end.formatted(date: .omitted, time: .shortened)
        return first == last ? first : first + " – " + last
    }

    static func picks(_ moments: [Moment], from available: [String: PHAsset], active: String, resume: String = "") -> [Self] {
        var started = [Self]()
        var highlights = [Self]()
        var others = [Self]()
        var days = Set<Date>()
        let calendar = Calendar.current
        let anchor = available[resume] == nil ? nil : moments.first { $0.ids.contains(resume) }
        if let date = anchor?.end { days.insert(calendar.startOfDay(for: date)) }
        if let focused = moments.first(where: { $0.id == active }), let date = focused.end {
            let remaining = focused.ids.count { available[$0] != nil }
            if remaining > 0 && remaining < focused.ids.count {
                days.insert(calendar.startOfDay(for: date))
            }
        }
        for moment in moments {
            var assets = moment.ids.compactMap { available[$0] }
            guard !assets.isEmpty else { continue }
            let anchored = moment.id == anchor?.id
            if anchored, let index = assets.firstIndex(where: { $0.localIdentifier == resume }), index > 0 {
                assets = Array(assets[index...] + assets[..<index])
            }
            let partial = (anchored || moment.id == active) && assets.count < moment.ids.count
            let pending = Self(source: moment, assets: assets, inProgress: partial)
            if anchored {
                started.insert(pending, at: 0)
            } else if partial {
                started.append(pending)
            } else if assets.count > 1, let date = moment.end, days.insert(calendar.startOfDay(for: date)).inserted {
                highlights.append(pending)
            } else {
                others.append(pending)
            }
        }
        return started + highlights + others
    }
}

nonisolated struct PendingLibrary {
    let moments: [PendingMoment]
    let byID: [String: PHAsset]
    let photos: [PHAsset]
    let videos: [PHAsset]
    let screenshots: [PHAsset]
    let unfiled: [PHAsset]
    let laterCount: Int

    func day(containing asset: PHAsset, calendar: Calendar = .current) -> ReviewBatch {
        func startingHere(_ assets: [PHAsset]) -> [PHAsset] {
            guard let index = assets.firstIndex(where: { $0.localIdentifier == asset.localIdentifier }) else { return [asset] + assets }
            guard index > 0 else { return assets }
            return Array(assets[index...] + assets[..<index])
        }
        guard let date = asset.creationDate, let day = calendar.dateInterval(of: .day, for: date) else {
            let group = moments.first { $0.source.ids.contains(asset.localIdentifier) }
            return ReviewBatch(assets: startingHere(group?.assets ?? []), title: String(localized: "moments.grid"))
        }
        var matches = [PHAsset]()
        for moment in moments {
            guard let first = moment.source.start, let last = moment.source.end,
                  first < day.end, last >= day.start else { continue }
            matches.append(contentsOf: moment.assets.filter {
                guard let time = $0.creationDate else { return false }
                return time >= day.start && time < day.end
            })
        }
        return ReviewBatch(assets: startingHere(matches), title: date.formatted(.dateTime.year().month().day()))
    }

    func continuing(from id: String, in batch: ReviewBatch) -> [PendingMoment] {
        let upcoming = Set(batch.assets.map(\.localIdentifier))
        guard upcoming.contains(id) else { return moments }
        var day = [PendingMoment]()
        var earlier = [PendingMoment]()
        var remaining = [PendingMoment]()
        for group in moments {
            guard !upcoming.isDisjoint(with: group.source.ids) else {
                remaining.append(group)
                continue
            }
            func part(_ assets: [PHAsset]) -> PendingMoment {
                PendingMoment(source: group.source, assets: assets, inProgress: group.inProgress)
            }
            let picked = group.assets.filter { upcoming.contains($0.localIdentifier) }
            if let start = picked.firstIndex(where: { $0.localIdentifier == id }) {
                day.append(part(Array(picked[start...])))
                if start > 0 { earlier.append(part(Array(picked[..<start]))) }
            } else if !picked.isEmpty {
                if day.isEmpty { earlier.append(part(picked)) }
                else { day.append(part(picked)) }
            }
            let rest = group.assets.filter { !upcoming.contains($0.localIdentifier) }
            if !rest.isEmpty { remaining.append(part(rest)) }
        }
        return day + earlier + remaining
    }

    @concurrent
    static func load(_ assets: [PHAsset], moments: [Moment], filed: Set<String>,
                     decisions: [String: PhotoDecision], active: String, resume: String = "") async -> Self {
        var photos = [PHAsset]()
        var videos = [PHAsset]()
        var screenshots = [PHAsset]()
        var unfiled = [PHAsset]()
        var byID = [String: PHAsset]()
        var laterCount = 0
        for asset in assets {
            let id = asset.localIdentifier
            if let decision = decisions[id], decision != .undecided {
                if decision == .later { laterCount += 1 }
                continue
            }
            if asset.mediaType == .video {
                videos.append(asset)
            } else {
                photos.append(asset)
                byID[id] = asset
                if asset.mediaSubtypes.contains(.photoScreenshot) { screenshots.append(asset) }
                if !filed.contains(id) { unfiled.append(asset) }
            }
        }
        return Self(moments: PendingMoment.picks(moments, from: byID, active: active, resume: resume), byID: byID, photos: photos, videos: videos,
                    screenshots: screenshots, unfiled: unfiled, laterCount: laterCount)
    }
}
