import Foundation

struct MomentSelection {
    private(set) var order = [String]()
    private var members = [String: Set<String>]()

    var isEmpty: Bool { order.isEmpty }
    var photoCount: Int { members.values.reduce(0) { $0 + $1.count } }

    func number(of id: String) -> Int? {
        order.firstIndex(of: id).map { $0 + 1 }
    }

    mutating func toggle(_ id: String, photos: [String]) {
        if members.removeValue(forKey: id) != nil {
            order.removeAll { $0 == id }
        } else if !photos.isEmpty {
            order.append(id)
            members[id] = Set(photos)
        }
    }

    mutating func reconcile(_ available: [String: Set<String>]) {
        order.removeAll { id in
            guard let current = available[id], current == members[id] else {
                members.removeValue(forKey: id)
                return true
            }
            return false
        }
    }
}
