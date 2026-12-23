import Foundation

/// 휴지통에서 되돌리거나 지울 대상. 고른 사진이 하나라도 사라지면 다시 고를 때까지 아무것도 대상이 아니다.
enum TrashPick: Equatable {
    case everything
    case some(Set<String>)
    case lost

    var ids: Set<String> { if case .some(let ids) = self { ids } else { [] } }

    mutating func toggle(_ id: String) {
        let next = ids.symmetricDifference([id])
        self = next.isEmpty ? .everything : .some(next)
    }

    /// 휴지통의 사진이 달라질 때마다 부른다.
    mutating func update(items: [String]) {
        if !ids.isSubset(of: items) { self = .lost }
    }

    func targets(in items: [String]) -> [String] {
        switch self {
        case .everything: items
        case .some(let ids): items.filter(ids.contains)
        case .lost: []
        }
    }
}
