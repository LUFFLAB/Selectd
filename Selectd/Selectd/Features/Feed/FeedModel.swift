import Foundation

/// 지금 보는 롤과 사진. 어떤 사진을 남기고 버렸는지는 DecisionManager만 안다.
@Observable
@MainActor
final class FeedModel {
    /// 짧은 사이에 이어 찍은 사진. 사용자가 열 때만 한꺼번에 펼친다.
    struct Burst: Equatable {
        let shots: [Shot]
    }

    private static let rollKey = "feed_roll"
    private static let shotKey = "feed_take"
    private static let pausedKey = "feed_paused"

    let decisions: DecisionManager
    private let seen: SeenPhotos
    private(set) var index = RollIndex()
    private(set) var rollID: String?
    private(set) var shotID: String?
    private(set) var isFinished = false
    /// 다 끝낼 때마다 는다. 끝낸 뒤 다시 돌아와 정해도 홈을 연다.
    private(set) var finishes = 0
    private var order: [String] = []
    /// 보관함을 새로 받을 때마다 는다.
    private var version = 0
    private var anniversaries: [(id: String, years: Int)] = []
    /// 사용자가 연 묶음을 다 끝내지 않고 나왔는지
    private var isPaused: Bool
    private var trail: [String] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let today: () -> Date

    init(decisions: DecisionManager, seen: SeenPhotos, defaults: UserDefaults = .standard, today: @escaping () -> Date = { .now }) {
        self.decisions = decisions
        self.seen = seen
        self.defaults = defaults
        self.today = today
        isPaused = defaults.object(forKey: Self.pausedKey) as? Bool ?? (defaults.string(forKey: Self.rollKey) != nil)
    }

    // MARK: - 읽기

    var roll: Roll? { rollID.flatMap { index.rolls[$0] } }
    var current: Shot? { place.flatMap { roll?.shots[$0] }.flatMap { isVisible($0) ? $0 : nil } }
    @ObservationIgnored private var lastPlace = 0
    /// 사진을 미는 동안 프레임마다 읽으므로, 자리가 그대로면 수만 장을 다시 훑지 않는다.
    private var place: Int? {
        guard let shots = roll?.shots else { return nil }
        if shots.indices.contains(lastPlace), shots[lastPlace].id == shotID { return lastPlace }
        guard let found = shots.firstIndex(where: { $0.id == shotID }) else { return nil }
        lastPlace = found
        return found
    }

    private func isVisible(_ shot: Shot) -> Bool { decisions.decision(for: shot.id) != .trashed }
    func isPending(_ shot: Shot) -> Bool { decisions.decision(for: shot.id) == nil }

    func shots(in roll: Roll) -> [Shot] { roll.shots.filter(isVisible) }
    func remaining(in roll: Roll) -> Int { roll.shots.count(where: isPending) }
    var remaining: Int { roll.map(remaining(in:)) ?? 0 }

    /// 보던 사진과 이어 찍은 사진 가운데 아직 정하지 않은 것. 이미 남긴 컷이 한꺼번에 고를 때 섞이지 않게 한다.
    /// 촬영 시각만 보고 묶으므로 스크린샷과 영상은 넣지 않는다.
    var burst: Burst? {
        guard let current, current.kind == .photo, isPending(current), let take = roll?.takes.first(where: { $0.shots.contains(current) }) else { return nil }
        let shots = take.shots.filter(isPending)
        return shots.count > 1 ? Burst(shots: shots) : nil
    }

    /// 달력에서 그날을 대표하는 사진. 남긴 사진이 있으면 그중 하나를 쓴다.
    func cover(of roll: Roll) -> Shot? {
        roll.shots.first { decisions.decision(for: $0.id) == .kept && $0.kind != .screenshot }
            ?? roll.shots.first { isVisible($0) && $0.kind != .screenshot }
            ?? roll.shots.first(where: isVisible)
    }

    /// 남은 사진이 있는 지난해들의 오늘
    var pastToday: [(roll: Roll, years: Int)] {
        anniversaries.compactMap { past in
            index.rolls[past.id].flatMap { $0.shots.contains(where: isPending) ? ($0, past.years) : nil }
        }
    }

    var yearsAgo: Int? { rollID.flatMap { index.yearsAgo($0, today: today()) } }

    /// 이어서 정리할 사진. 하던 묶음에 남은 사진이 없으면 다음 날을 고른다.
    var upNext: (roll: Roll, shot: Shot)? { ahead.resume }

    /// 하다가 나온 묶음. 홈 맨 위에서 보던 사진부터 이어 간다.
    var paused: (roll: Roll, shot: Shot)? {
        guard isPaused, !isFinished, let next = upNext, next.roll.id == rollID else { return nil }
        return next
    }

    /// 넘기면 보일 사진
    var upcoming: Shot? { ahead.upcoming }

    private struct Spot: Equatable {
        let roll: String?
        let shot: String?
        let revision: Int
        let version: Int
    }

    private typealias Ahead = (upcoming: Shot?, resume: (roll: Roll, shot: Shot)?)
    @ObservationIgnored private var memo: (spot: Spot, ahead: Ahead)?

    /// 사진을 미는 동안 프레임마다 읽으므로, 자리나 결정이 바뀔 때만 다시 찾는다.
    private var ahead: Ahead {
        let spot = Spot(roll: rollID, shot: shotID, revision: decisions.revision, version: version)
        if let memo, memo.spot == spot { return memo.ahead }
        let resume = roll.flatMap { roll in pending(in: roll, from: place ?? 0).map { (roll, $0) } } ?? elsewhere()
        let ahead: Ahead = (current.flatMap(destination)?.shot, resume)
        memo = (spot, ahead)
        return ahead
    }

    /// 곧 보일 사진과 바로 앞 사진. 한 롤에 수만 장이 있어도 가까운 것만 찾는다.
    var nearby: [Shot] {
        guard let roll, let place else { return [] }
        let before = roll.shots[..<place].last(where: isVisible)
        let near = Array(roll.shots[place...].lazy.filter(isVisible).prefix(6))
        return near + [before, upcoming].compactMap { $0 }.filter { !near.contains($0) }
    }

    /// 이대로 넘기면 차례로 볼 사진. 미리 받아 두는 데 쓴다.
    func queue(_ count: Int) -> [Shot] {
        guard let start = isFinished ? nil : roll, let place else { return [] }
        var shots = Array(start.shots[place...].lazy.filter(isPending).prefix(count))
        // 뒤쪽을 다 보면 건너뛴 앞쪽으로 돌아간다.
        shots += start.shots[..<place].lazy.filter(isPending).prefix(count - shots.count)
        guard start.isDay else { return shots }
        for id in order where shots.count < count && id != start.id {
            guard let next = index.rolls[id], next.isDay else { continue }
            shots += next.shots.lazy.filter(isPending).prefix(count - shots.count)
        }
        return shots
    }

    // MARK: - 자리 찾기

    private func pending(in roll: Roll, from place: Int, except id: String? = nil) -> Shot? {
        let wanted = { [self] (shot: Shot) in shot.id != id && isPending(shot) }
        return roll.shots[min(place, roll.shots.count)...].first(where: wanted) ?? roll.shots.first(where: wanted)
    }

    private func elsewhere(except id: String? = nil) -> (roll: Roll, shot: Shot)? {
        // 하다가 만 다른 묶음으로는 넘어가지 않는다.
        for next in order where next != rollID {
            if let roll = index.rolls[next], roll.isDay, let shot = pending(in: roll, from: 0, except: id) { return (roll, shot) }
        }
        return nil
    }

    /// 넘기면 갈 곳. 뒤에 겹쳐 보이는 사진과 실제로 넘어가는 사진이 언제나 같다.
    private func destination(after shot: Shot) -> (roll: Roll, shot: Shot)? {
        guard let roll, let place = roll.shots.firstIndex(of: shot) else { return elsewhere(except: shot.id) }
        // 되짚어 보는 중이면 이미 정한 사진도 차례로 지나간다.
        if !isPending(shot), let next = roll.shots[(place + 1)...].first(where: isVisible) { return (roll, next) }
        return pending(in: roll, from: place + 1, except: shot.id).map { (roll, $0) }
            ?? (roll.isDay ? elsewhere(except: shot.id) : nil)
    }

    /// 사진이 늘거나 줄면 장소와 여행의 경계가 달라질 수 있어, 보던 사진이 든 묶음을 다시 찾는다.
    /// 둘로 나뉘면 앞쪽이 같은 이름으로 남으므로 이름만 보고 정하지 않는다. 묶음이 없어졌으면 그 사진을 찍은 날로 간다.
    private func follow(_ id: String?, _ shot: String?) -> String? {
        guard let id, let shot, id.hasPrefix("trip-") || id.hasPrefix("place-"), index.shot(shot) != nil else { return id }
        let holds = { (shots: [Shot]) in shots.contains { $0.id == shot } }
        if let roll = index.rolls[id], holds(roll.shots) { return id }
        return (index.trips + index.places).first { $0.id.prefix(5) == id.prefix(5) && holds($0.shots) }?.id
            ?? index.days.first { index.rolls[$0].map { holds($0.shots) } ?? false } ?? id
    }

    func update(_ index: RollIndex) {
        let old = roll
        self.index = index
        let today = today()
        anniversaries = index.days.compactMap { id in index.yearsAgo(id, today: today).map { (id, $0) } }
        version += 1
        // 보던 사진이 사라졌거나 이미 정한 사진이면 그 뒤에 남은 사진부터 이어 간다.
        let next = old.flatMap { old in
            let start = old.shots.firstIndex { $0.id == shotID } ?? 0
            return (old.shots[start...] + old.shots[..<start]).first { isPending($0) && index.shot($0.id) != nil }?.id
        }
        if rollID != nil { rollID = follow(rollID, next ?? shotID) }
        let saved = follow(defaults.string(forKey: Self.rollKey), defaults.string(forKey: Self.shotKey))
        order = index.order(resuming: rollID ?? saved, today: today)
        // 홈에서 고른 묶음이 통째로 사라졌으면 다른 날로 끌고 가지 않는다.
        if let old, !old.isDay, !isFinished, roll.map(remaining(in:)) ?? 0 == 0 {
            finish()
            return
        }
        // 다 끝냈거나 접근 권한이 돌아온 뒤에는 남은 사진부터 다시 찾는다.
        guard !isFinished, old != nil, roll != nil, shotID != nil else {
            resume(at: defaults.string(forKey: Self.shotKey))
            return
        }
        if current == nil { resume(at: next) }
    }

    private func resume(at saved: String?) {
        guard let first = order.first, index.rolls[first] != nil else {
            rollID = nil
            shotID = nil
            isFinished = true
            return
        }
        rollID = first
        shotID = saved
        guard let next = upNext else {
            finish()
            return
        }
        if next.roll.id != first || first != follow(defaults.string(forKey: Self.rollKey), saved) { pause(false) }
        go(to: next.roll, next.shot)
    }

    /// 보던 자리부터 정하지 않은 사진을 찾는다. 홈에서 고른 묶음은 끝나면 다른 날로 넘어가지 않는다.
    private func settle() {
        guard let next = upNext, next.roll.id == rollID || roll?.isDay != false else {
            finish()
            return
        }
        go(to: next.roll, next.shot)
    }

    private func pause(_ on: Bool) {
        isPaused = on
        defaults.set(on, forKey: Self.pausedKey)
    }

    private func go(to roll: Roll, _ shot: Shot?) {
        if let rollID, rollID != roll.id { trail.append(rollID) }
        rollID = roll.id
        shotID = shot?.id
        isFinished = false
        defaults.set(rollID, forKey: Self.rollKey)
        defaults.set(shotID, forKey: Self.shotKey)
    }

    private func finish() {
        isFinished = true
        pause(false)
        finishes += 1
    }

    /// 홈, 격자, 달력에서 고른 사진으로 간다.
    func open(_ id: String, shot: String? = nil) {
        guard let roll = index.rolls[id] else { return }
        pause(true)
        // 새로 고른 묶음의 첫 사진에서 뒤로 가도 다른 묶음으로 튀지 않는다.
        rollID = id
        trail = []
        let picked = shot.flatMap { id in roll.shots.first { $0.id == id && isVisible($0) } }
        go(to: roll, picked ?? pending(in: roll, from: 0) ?? roll.shots.first(where: isVisible))
    }

    private var before: (roll: Roll, shot: Shot)? {
        guard let roll else { return nil }
        if let shot = roll.shots[..<(place ?? roll.shots.count)].last(where: isVisible) { return (roll, shot) }
        guard let earlier = trail.last.flatMap({ index.rolls[$0] }), let shot = earlier.shots.last(where: isVisible) else { return nil }
        return (earlier, shot)
    }

    var hasPrevious: Bool { before != nil }

    /// 결정은 그대로 두고 앞 사진을 다시 본다.
    func previous() {
        guard let before else { return }
        if before.roll.id != rollID {
            trail.removeLast()
            rollID = before.roll.id
        }
        go(to: before.roll, before.shot)
    }

    // MARK: - 정하기

    /// 넘긴 사진은 남긴다. 저장하지 못하면 그 자리에 머문다.
    @discardableResult
    func pass() -> Bool {
        guard let current else { return false }
        return leave(current) { decisions.keep([current.id]) }
    }

    /// 아직 받지 못해 보이지 않는 사진은 버리지 않고 그 자리에 머문다.
    @discardableResult
    func trash() -> Bool {
        guard let current, let photo = seen.photo(current.id) else { return false }
        return leave(current) { decisions.trash([photo]) }
    }

    private func leave(_ shot: Shot, saving save: () -> Bool) -> Bool {
        let next = destination(after: shot)
        let known = next.flatMap { decisions.decision(for: $0.shot.id) }
        guard save() else { return false }
        if let next { go(to: next.roll, next.shot) } else { finish() }
        // 넘어갈 사진을 그사이 위젯에서 정했을 수 있다.
        if let next, decisions.decision(for: next.shot.id) != known { settle() }
        return true
    }

    /// 격자에서 고른 여러 장을 버린다. 보던 사진도 버렸으면 남은 사진으로 옮긴다. 실제로 버린 사진만 돌려준다.
    @discardableResult
    func trash(picked ids: [String]) -> [String] {
        let before = decisions.revision
        let photos = seen.photos(picked: ids)
        guard decisions.trash(photos) else { return [] }
        if decisions.revision != before, current.map(isPending) != true { settle() }
        return photos.map(\.id)
    }

    /// 방금 버린 사진을 되돌릴 자리. 위젯이 먼저 버린 사진이었으면 되돌릴 것은 다른 사진이므로 없다.
    func undoPoint(for ids: [String]) -> Int? {
        guard let change = decisions.lastChange, Set(change.ids).isSubset(of: ids) else { return nil }
        return decisions.revision
    }

    @discardableResult
    func undo() -> DecisionChange? {
        guard let change = decisions.undo() else {
            // 되돌릴 것은 없어도 보던 사진을 그사이 위젯에서 버렸을 수 있다.
            if !isFinished, current == nil { settle() }
            return nil
        }
        let ids = Set(change.ids)
        for id in [rollID].compactMap({ $0 }) + index.days {
            guard let roll = index.rolls[id], let shot = roll.shots.first(where: { ids.contains($0.id) && isVisible($0) }) else { continue }
            go(to: roll, shot)
            break
        }
        // 예전 버전의 휴지통에서 되살린 일을 취소하면 보던 사진이 사라질 수 있다.
        if current == nil { settle() }
        return change
    }
}
