import Foundation

struct Comparison {
    struct Pair: Equatable {
        let first: String
        let second: String

        func contains(_ id: String) -> Bool { first == id || second == id }
    }

    let ids: [String]
    let suggested: String
    private let favorites: Set<String>
    private(set) var kept: Set<String>
    private(set) var pair: Pair
    private var previous: [Pair] = []

    var shown: Int { previous.count + 2 }
    var isFinalPair: Bool { shown == ids.count }
    var canStepBack: Bool { !previous.isEmpty }
    var group: SimilarPhotoGroup { SimilarPhotoGroup(ids: ids, suggestedID: suggested) }

    init?(ids: [String], suggested: String, favorites: Set<String>) {
        guard ids.count > 1, Set(ids).count == ids.count, ids.contains(suggested) else { return nil }
        self.ids = ids
        self.suggested = suggested
        pair = Pair(first: ids[0], second: ids[1])
        self.favorites = favorites.intersection(ids)
        kept = self.favorites.union([suggested])
    }

    mutating func advance(keeping id: String) {
        guard pair.contains(id), !isFinalPair else { return }
        let next = ids[shown]
        previous.append(pair)
        pair = pair.first == id ? Pair(first: id, second: next) : Pair(first: next, second: id)
        kept = favorites.union([id])
    }

    mutating func stepBack() {
        guard let prior = previous.popLast() else { return }
        pair = prior
        if let earlier = previous.last {
            kept = favorites.union([earlier.contains(pair.first) ? pair.first : pair.second])
        } else {
            kept = favorites.union([suggested])
        }
    }

    func finalDecision(keeping id: String) -> [String: PhotoDecision]? {
        guard isFinalPair, pair.contains(id) else { return nil }
        var result = self
        result.keepOnly(id)
        return result.decisions
    }

    var keepAll: [String: PhotoDecision] {
        Dictionary(uniqueKeysWithValues: ids.map { ($0, .kept) })
    }

    mutating func toggle(_ id: String) {
        guard ids.contains(id) else { return }
        if !kept.insert(id).inserted { kept.remove(id) }
    }

    mutating func selectAll(_ selected: Bool) {
        kept = selected ? Set(ids) : []
    }

    mutating func keepOnly(_ id: String) {
        guard ids.contains(id) else { return }
        kept = [id]
    }

    var decisions: [String: PhotoDecision] {
        guard !kept.isEmpty else { return [:] }
        return Dictionary(uniqueKeysWithValues: ids.map { ($0, kept.contains($0) ? .kept : .trashed) })
    }
}
