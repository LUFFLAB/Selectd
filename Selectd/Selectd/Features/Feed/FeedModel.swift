import Foundation

/// 지금 보는 롤과 장면. 어떤 사진을 남기고 버렸는지는 DecisionManager만 안다.
@Observable
@MainActor
final class FeedModel {
    struct Page: Identifiable, Equatable {
        let id: String
        let shots: [Shot]
        var single: Shot? { shots.count == 1 ? shots[0] : nil }
    }

    enum Position: Equatable {
        case page(String)
        /// 그날 남긴 사진을 모아 보는 마지막 자리
        case end
    }

    static let recapMinimum = 6
    private static let rollKey = "feed_roll"
    private static let takeKey = "feed_take"

    let decisions: DecisionManager
    private(set) var index = RollIndex()
    private(set) var rollID: String?
    private(set) var position = Position.end
    private(set) var isFinished = false
    /// 다 끝낼 때마다 는다. 끝낸 뒤 다시 돌아와 정해도 달력을 연다.
    private(set) var finishes = 0
    /// 화면에 실제로 나온 사진인지 확인한다.
    @ObservationIgnored var isShown: (String) -> Bool = { _ in true }
    /// 장면에서 버리려고 쓸어 놓은 컷. 휴지통을 누르거나 넘길 때 반영한다.
    private(set) var cuts: Set<String> = []
    /// 휴지통이 그려 보여 주기만 한 X. 휴지통을 한 번 더 눌러야 버린다.
    private var previewed: Set<String> = []
    private var picked: Set<String> = []
    private var order: [String] = []
    private var anniversaries: [(id: String, years: Int)] = []
    private var trail: [String] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let today: () -> Date

    init(decisions: DecisionManager, defaults: UserDefaults = .standard, today: @escaping () -> Date = { .now }) {
        self.decisions = decisions
        self.defaults = defaults
        self.today = today
    }

    // MARK: - 읽기

    var roll: Roll? { rollID.flatMap { index.rolls[$0] } }
    var pages: [Page] { roll.map(pages(in:)) ?? [] }
    var page: Page? {
        guard case .page(let id) = position, let take = roll?.takes.first(where: { $0.id == id }) else { return nil }
        return visible(take)
    }

    /// 보던 장면과 앞뒤 reach개. 한 롤에 수만 장이 있어도 가까운 장면만 만든다.
    func nearby(_ reach: Int) -> (pages: [Page], current: Int) {
        guard let takes = roll?.takes else { return ([], 0) }
        var place = takes.count
        if case .page(let id) = position { place = takes.firstIndex { $0.id == id } ?? place }
        // 하루 끝에서는 마지막 장면을 기준으로 삼으므로 그만큼 하나 더 가져온다.
        let before = takes[..<place].reversed().lazy.compactMap(visible).prefix(position == .end ? reach + 1 : reach)
        let after = takes[place...].lazy.compactMap(visible).prefix(reach + 1)
        let pages = before.reversed() + after
        return (pages, min(before.count, max(0, pages.count - 1)))
    }

    func pages(in roll: Roll) -> [Page] { roll.takes.compactMap(visible) }

    private func visible(_ take: Take) -> Page? {
        let shots = take.shots.filter { decisions.decision(for: $0.id) != .trashed }
        return shots.isEmpty ? nil : Page(id: take.id, shots: shots)
    }

    func isPending(_ page: Page) -> Bool { page.shots.contains { decisions.decision(for: $0.id) == nil } }
    func isPending(_ roll: Roll) -> Bool {
        roll.takes.contains { $0.shots.contains { decisions.decision(for: $0.id) == nil } }
    }

    func remaining(in roll: Roll) -> Int {
        roll.takes.reduce(0) { $0 + $1.shots.count { decisions.decision(for: $0.id) == nil } }
    }

    var remaining: Int { roll.map(remaining(in:)) ?? 0 }
    var kept: [Shot] { roll?.shots.filter { decisions.decision(for: $0.id) == .kept } ?? [] }

    /// 달력에서 그날을 대표하는 사진. 남긴 사진이 있으면 그중 하나를 쓴다.
    func cover(of roll: Roll) -> Shot? {
        let shots = roll.shots
        return shots.first { decisions.decision(for: $0.id) == .kept && $0.kind != .screenshot }
            ?? shots.first { decisions.decision(for: $0.id) != .trashed && $0.kind != .screenshot }
            ?? shots.first { decisions.decision(for: $0.id) != .trashed }
    }

    /// 다른 날을 보는 중일 때만 알려 줄 지난해들의 오늘
    var anniversary: (id: String, years: Int)? {
        anniversaries.first { $0.id != rollID && index.rolls[$0.id].map(isPending) == true }
    }

    var yearsAgo: Int? { rollID.flatMap { index.yearsAgo($0, today: today()) } }

    // MARK: - 자리 찾기

    func update(_ index: RollIndex) {
        let old = roll
        self.index = index
        let today = today()
        anniversaries = index.days.compactMap { id in index.yearsAgo(id, today: today).map { (id, $0) } }
        defer {
            // 접근할 수 없게 된 컷의 표시는 버린다. 낱장에는 표시가 보이지 않으므로 남기지 않는다.
            cuts.formIntersection(page.flatMap { $0.single == nil ? $0.shots.map(\.id) : nil } ?? [])
        }
        order = index.order(resuming: rollID ?? defaults.string(forKey: Self.rollKey), today: today)
        // 다 끝냈거나 접근 권한이 돌아온 뒤에는 남은 사진부터 다시 찾는다.
        if rollID == nil || isFinished {
            resume(at: defaults.string(forKey: Self.takeKey))
            return
        }
        guard let roll else {
            resume(at: nil)
            return
        }
        guard case .page(let id) = position else { return }
        if roll.takes.contains(where: { $0.id == id }) {
            if page == nil { move(from: id) }
        } else {
            // 사진이 늘거나 줄어 장면이 다시 묶이면 보던 사진이 든 장면을 찾는다.
            let members = Set(old?.takes.first { $0.id == id }?.shots.map(\.id) ?? [])
            if let take = roll.takes.first(where: { !members.isDisjoint(with: $0.shots.map(\.id)) }), visible(take) != nil {
                go(.page(take.id))
            } else {
                resume(at: nil)
            }
        }
    }

    private func resume(at saved: String?) {
        guard let first = order.first, let roll = index.rolls[first] else {
            rollID = nil
            isFinished = true
            return
        }
        guard isPending(roll) else {
            rollID = first
            move(from: nil)
            return
        }
        rollID = first
        let pages = pages(in: roll)
        let start = saved.flatMap { id in
            pages.firstIndex { $0.id == id || $0.shots.contains { $0.id == id } }
        } ?? 0
        let page = pages[start...].first(where: isPending) ?? pages.first(where: isPending)
        go(page.map { .page($0.id) } ?? .end)
    }

    private func go(_ position: Position) {
        if position != self.position { picked = [] }
        self.position = position
        cuts = []
        previewed = []
        isFinished = false
        defaults.set(rollID, forKey: Self.rollKey)
        if case .page(let id) = position { defaults.set(id, forKey: Self.takeKey) }
    }

    /// 필름을 문지른 만큼 옮기고, 실제로 옮긴 장면 수를 돌려준다.
    func skim(by steps: Int) -> Int {
        let (pages, current) = nearby(abs(steps))
        guard !pages.isEmpty else { return 0 }
        let target = min(pages.count - 1, max(0, current + steps))
        jump(to: pages[target].id)
        return target - current
    }

    func jump(to id: String) {
        guard position != .page(id), roll?.takes.first(where: { $0.id == id }).flatMap(visible) != nil else { return }
        go(.page(id))
    }

    /// 격자나 달력에서 고른 사진이 든 장면으로 간다.
    func open(_ id: String, shot: String? = nil) {
        guard let roll = index.rolls[id] else { return }
        if let rollID, rollID != id { trail.append(rollID) }
        rollID = id
        let pages = pages(in: roll)
        let target = shot.flatMap { shot in pages.first { $0.shots.contains { $0.id == shot } } }
            ?? pages.first(where: isPending) ?? pages.first
        go(target.map { .page($0.id) } ?? .end)
    }

    func next() {
        switch position {
        case .page(let id): move(from: id)
        case .end: move(from: nil)
        }
    }

    func previous() {
        guard let roll else { return }
        switch position {
        case .end:
            if let last = pages(in: roll).last { go(.page(last.id)) }
        case .page(let id):
            let place = roll.takes.firstIndex { $0.id == id } ?? 0
            if let before = roll.takes[..<place].last(where: { visible($0) != nil }) {
                go(.page(before.id))
            } else if let last = trail.popLast(), let earlier = index.rolls[last], let page = pages(in: earlier).last {
                rollID = last
                go(.page(page.id))
            }
        }
    }

    var hasPrevious: Bool {
        guard let roll, case .page(let id) = position else { return true }
        return !trail.isEmpty || roll.takes.first { visible($0) != nil }?.id != id
    }

    /// 다음에 보일 장면. 그날 남긴 사진을 모아 볼 차례이거나 다 끝났다면 비어 있다.
    var upcoming: Page? {
        guard let ahead, case .page(let id) = ahead.position else { return nil }
        return index.rolls[ahead.roll]?.takes.first { $0.id == id }.flatMap(visible)
    }

    var upcomingDay: Date? { ahead.flatMap { index.rolls[$0.roll]?.day } }
    var recapFollows: Bool { ahead?.position == .end }

    private var ahead: (roll: String, position: Position)? {
        if case .page(let id) = position { destination(after: id) } else { destination(after: nil) }
    }

    /// 위쪽에 이어 붙는 앞 장면
    var preceding: Page? {
        guard let roll else { return nil }
        var place = roll.takes.count
        if case .page(let id) = position { place = roll.takes.firstIndex { $0.id == id } ?? place }
        return roll.takes[..<place].last { visible($0) != nil }.flatMap(visible)
            ?? trail.last.flatMap { index.rolls[$0]?.takes.last { visible($0) != nil } }.flatMap(visible)
    }

    /// 넘기면 갈 곳. 미리 보여 주는 장면과 실제로 넘어가는 장면이 언제나 같다.
    private func destination(after id: String?) -> (roll: String, position: Position)? {
        if let id, let roll {
            let place = roll.takes.firstIndex { $0.id == id } ?? 0
            if let after = roll.takes[(place + 1)...].first(where: { visible($0) != nil }) { return (roll.id, .page(after.id)) }
            if let left = pages(in: roll).first(where: { $0.id != id && isPending($0) }) { return (roll.id, .page(left.id)) }
            // 보고 있는 장면도 넘기면 남는다.
            let keeping = roll.takes.reduce(0) { sum, take in
                sum + take.shots.count {
                    decisions.decision(for: $0.id) == .kept
                        || take.id == id && decisions.decision(for: $0.id) == nil && !cuts.contains($0.id)
                }
            }
            if roll.isDay, keeping >= Self.recapMinimum { return (roll.id, .end) }
        }
        for next in order.filter({ $0 != rollID }) + [rollID].compactMap({ $0 }) {
            if let roll = index.rolls[next], let page = roll.takes.first(where: { take in
                (id == nil || take.id != id) && visible(take).map(isPending) == true
            }) { return (next, .page(page.id)) }
        }
        return nil
    }

    private func move(from id: String?) {
        guard let next = destination(after: id) else {
            if page == nil { position = .end }
            isFinished = true
            finishes += 1
            return
        }
        if let rollID, rollID != next.roll { trail.append(rollID) }
        rollID = next.roll
        go(next.position)
    }

    // MARK: - 정하기

    /// 넘긴 사진은 남기고 직접 쓸어 놓은 컷은 휴지통으로 보낸다. 휴지통이 X만 그려 둔 컷은 정하지 않은 채 둔다.
    func pass() {
        guard let page else {
            next()
            return
        }
        let marks = page.shots.compactMap { shot -> Mark? in
            if page.single == nil, cuts.contains(shot.id) {
                return previewed.contains(shot.id) ? nil : Mark(id: shot.id, decision: .trashed)
            }
            return decisions.decision(for: shot.id) == nil ? Mark(id: shot.id, decision: .kept) : nil
        }
        if decisions.set(marks) { move(from: page.id) }
    }

    /// 손으로 고른 사진만 받는다. 남은 컷까지 다 정한 장면이면 기다리지 않고 넘어간다.
    func trash(_ ids: [String]) {
        guard !ids.isEmpty, decisions.set(.trashed, for: ids) else { return }
        cuts = []
        if case .page(let id) = position, page.map({ !isPending($0) }) ?? true { move(from: id) }
    }

    /// 격자에서 고른 여러 장. 보던 장면이 사라지면 다음으로 옮긴다.
    @discardableResult
    func decide(_ ids: [String], _ decision: PhotoDecision) -> Bool {
        let before = decisions.revision
        guard decisions.set(decision, for: ids) else { return false }
        guard decisions.revision != before else { return true }
        cuts = []
        if case .page(let id) = position, page.map({ !isPending($0) }) ?? true { move(from: id) }
        return true
    }

    @discardableResult
    func undo() -> DecisionChange? {
        guard let change = decisions.undo() else { return nil }
        cuts = []
        let ids = Set(change.ids)
        let holds = { [self] (roll: Roll) in
            roll.takes.first { !ids.isDisjoint(with: $0.shots.map(\.id)) && visible($0) != nil }?.id
        }
        if let roll, let take = holds(roll) {
            go(.page(take))
        } else {
            for id in index.days {
                guard let roll = index.rolls[id], let take = holds(roll) else { continue }
                if let rollID { trail.append(rollID) }
                rollID = id
                go(.page(take))
                break
            }
        }
        // 휴지통에서 되살린 일을 취소하면 보던 장면이 사라질 수 있다.
        if case .page(let id) = position, page == nil { move(from: id) }
        return change
    }

    // MARK: - 장면에서 고르기

    /// 동그라미 친 컷은 쓸어도 버려지지 않는다.
    func isCircled(_ id: String, in page: Page) -> Bool {
        decisions.decision(for: id) == .kept && (picked.contains(id) || isPending(page))
    }

    func toggleCircle(_ id: String) {
        guard let page, page.shots.contains(where: { $0.id == id }) else { return }
        if cuts.contains(id) {
            cuts.remove(id)
        } else if isCircled(id, in: page) {
            if !isPending(page) || decisions.set(nil, for: [id]) { picked.remove(id) }
        } else {
            // 마지막 컷을 고르면 장면이 다 정해지므로, 지금 보이는 동그라미를 함께 기억한다.
            let circled = page.shots.map(\.id).filter { isCircled($0, in: page) }
            if decisions.set(.kept, for: [id]) { picked.formUnion(circled + [id]) }
        }
    }

    func mark(_ ids: Set<String>) {
        guard let page else { return }
        cuts = Set(page.shots.map(\.id).filter { ids.contains($0) && isShown($0) && !isCircled($0, in: page) })
    }

    /// 휴지통을 누르면 버려질 컷. 빨간 X가 보이는 컷과 언제나 같다.
    var dropping: [String] {
        guard let page, page.single == nil else { return [] }
        return page.shots.map(\.id).filter(cuts.contains)
    }

    /// 휴지통을 처음 눌렀을 때 X가 붙을 컷 수. 동그라미를 친 뒤에만 알려 준다.
    var crossable: Int {
        guard let page, page.single == nil, cuts.isEmpty else { return 0 }
        let others = page.shots.count { !isCircled($0.id, in: page) }
        return others == page.shots.count ? 0 : others
    }

    /// 모든 컷에 동그라미를 쳤다면 버릴 것이 없다.
    var canDrop: Bool {
        page.map { page in page.single != nil || page.shots.contains { !isCircled($0.id, in: page) } } ?? false
    }

    /// 버릴 컷을 표시하지 않고 휴지통을 누르면 동그라미 밖의 컷에 먼저 X를 그려 보여 준다.
    func dropMarked() {
        let targets = dropping
        if targets.isEmpty {
            guard let page else { return }
            mark(Set(page.shots.map(\.id)))
            previewed = cuts
        } else {
            trash(targets)
        }
    }
}
