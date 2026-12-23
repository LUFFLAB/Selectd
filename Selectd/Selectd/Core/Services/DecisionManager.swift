import Foundation

struct DecisionHistoryItem {
    let assetID: String
    let previous: PhotoDecision
}

@Observable
@MainActor
final class DecisionManager {
    static let defaultMaxUndoCount = 30
    private let defaults: UserDefaults
    private let storageKey = "photo_decisions"
    private let groupKey = "later_comparisons"
    private var savedGroups: [SimilarPhotoGroup] {
        didSet { defaults.set(try? JSONEncoder().encode(savedGroups), forKey: groupKey) }
    }
    private(set) var revision = 0
    private(set) var trashedIDs: Set<String> = []
    private(set) var decisions: [String: PhotoDecision]
    private(set) var decisionHistory: [DecisionHistoryItem] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        decisions = defaults.data(forKey: storageKey).flatMap {
            try? JSONDecoder().decode([String: PhotoDecision].self, from: $0)
        } ?? [:]
        savedGroups = defaults.data(forKey: groupKey).flatMap {
            try? JSONDecoder().decode([SimilarPhotoGroup].self, from: $0)
        } ?? []
        savedGroups = groupsForLater(among: Set(decisions.keys))
        trashedIDs = Set(decisions.compactMap { $0.value == .trashed ? $0.key : nil })
    }

    enum ComparisonAction {
        case later(SimilarPhotoGroup)
        case decide([String: PhotoDecision])
    }

    struct ComparisonUndo {
        fileprivate let previousGroups: [SimilarPhotoGroup]
        fileprivate let previous: [String: PhotoDecision]
        fileprivate var revision: Int
    }

    @MainActor
    struct ComparisonHistory {
        private var entries = [ComparisonUndo]()

        func canUndo(in manager: DecisionManager) -> Bool {
            entries.last?.revision == manager.revision
        }

        mutating func record(_ action: ComparisonAction, in manager: DecisionManager) {
            if !canUndo(in: manager) { entries.removeAll() }
            entries.append(manager.applyComparison(action))
            if entries.count > manager.maxUndoCount { entries.removeFirst() }
        }

        mutating func undo(in manager: DecisionManager) -> Bool {
            guard let last = entries.last, manager.restoreComparison(last) else { return false }
            entries.removeLast()
            if !entries.isEmpty { entries[entries.count - 1].revision = manager.revision }
            return true
        }
    }

    func applyComparison(_ action: ComparisonAction) -> ComparisonUndo {
        let snapshot = savedGroups
        let changes: [String: PhotoDecision]
        switch action {
        case .later(let group):
            let ids = Set(group.ids)
            if !savedGroups.contains(where: { ids.isSubset(of: $0.ids) }) {
                savedGroups.removeAll { !ids.isDisjoint(with: $0.ids) }
                savedGroups.insert(group, at: 0)
            }
            changes = Dictionary(uniqueKeysWithValues: ids.map { ($0, .later) })
        case .decide(let values):
            changes = values
        }
        let previous = apply(changes)
        return ComparisonUndo(previousGroups: snapshot, previous: previous, revision: revision)
    }

    @discardableResult
    func restoreComparison(_ undo: ComparisonUndo) -> Bool {
        guard revision == undo.revision else { return false }
        savedGroups = undo.previousGroups
        apply(undo.previous)
        return true
    }

    func groupsForLater(among accessible: Set<String>) -> [SimilarPhotoGroup] {
        var remaining = accessible
        return savedGroups.compactMap { group in
            let ids = group.ids.filter { remaining.contains($0) && decisions[$0] == .later }
            guard ids.count >= 2 else { return nil }
            remaining.subtract(ids)
            return SimilarPhotoGroup(ids: ids, suggestedID: ids.contains(group.suggestedID) ? group.suggestedID : ids[0])
        }
    }

    var maxUndoCount: Int {
        let stored = defaults.integer(forKey: "max_undo_count")
        return stored > 0 ? stored : Self.defaultMaxUndoCount
    }

    var canUndo: Bool { !decisionHistory.isEmpty }

    func discardHistory(for unavailable: Set<String>) {
        decisionHistory.removeAll { unavailable.contains($0.assetID) }
    }

    @discardableResult
    func keepOnTap(_ assetID: String) -> Bool {
        switch getDecision(for: assetID) {
        case .trashed:
            return false
        case .kept:
            return true
        case .undecided, .later:
            set(.kept, for: assetID)
            save()
            return true
        }
    }

    func recordDecision(for assetID: String, decision: PhotoDecision) {
        decisionHistory.append(DecisionHistoryItem(assetID: assetID, previous: getDecision(for: assetID)))
        if decisionHistory.count > maxUndoCount { decisionHistory.removeFirst() }
        set(decision, for: assetID)
        save()
    }

    func undoLastDecision() -> String? {
        guard let item = decisionHistory.popLast() else { return nil }
        set(item.previous, for: item.assetID)
        save()
        return item.assetID
    }

    @discardableResult
    func apply(_ changes: [String: PhotoDecision]) -> [String: PhotoDecision] {
        var previous: [String: PhotoDecision] = [:]
        for (id, decision) in changes {
            previous[id] = getDecision(for: id)
            set(decision, for: id)
        }
        decisionHistory.removeAll { changes[$0.assetID] != nil }
        save()
        return previous
    }

    func restore(_ previous: [String: PhotoDecision], ifCurrent revision: Int) {
        guard revision == self.revision else { return }
        apply(previous)
    }

    func getDecision(for assetID: String) -> PhotoDecision {
        decisions[assetID] ?? .undecided
    }

    func getTrashedAssetIDs() -> [String] {
        Array(trashedIDs)
    }

    func batchRestore(assetIDs: [String]) {
        apply(Dictionary(uniqueKeysWithValues: Set(assetIDs).map { ($0, .undecided) }))
    }

    func resetAllDecisions() {
        decisions.removeAll()
        trashedIDs.removeAll()
        savedGroups.removeAll()
        decisionHistory.removeAll()
        save()
    }

    private func set(_ decision: PhotoDecision, for id: String) {
        if decision == .trashed {
            trashedIDs.insert(id)
        } else if decisions[id] == .trashed {
            trashedIDs.remove(id)
        }
        decisions[id] = decision == .undecided ? nil : decision
    }

    private func save() {
        revision += 1
        if let encoded = try? JSONEncoder().encode(decisions) {
            defaults.set(encoded, forKey: storageKey)
        }
    }
}
