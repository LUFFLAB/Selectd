import Foundation

nonisolated struct Mark: Equatable, Sendable {
    let id: String
    let decision: PhotoDecision?
}

/// 한 번의 조작을 한 줄로 덧붙이는 기록. 사진이 수만 장이어도 결정할 때마다 전체를 다시 쓰지 않는다.
nonisolated enum DecisionEntry: Equatable {
    case set([Mark])
    case undo
    /// 사진 앱에서 지운 항목은 기록과 실행 취소에서 함께 뺀다.
    case forget([String])
    /// 여기까지는 실행 취소할 수 없다.
    case seal

    var line: String {
        switch self {
        case .set(let marks):
            var parts: [String] = []
            var code = ""
            for mark in marks {
                let next = switch mark.decision { case .kept: "k"; case .trashed: "t"; case nil: "u" }
                if next != code { parts.append(next) }
                code = next
                parts.append(mark.id)
            }
            return parts.joined(separator: "\t")
        case .undo: return "z"
        case .forget(let ids): return (["f"] + ids).joined(separator: "\t")
        case .seal: return "s"
        }
    }

    init?(line: Substring) {
        let parts = line.split(separator: "\t").map(String.init)
        switch parts.first {
        case "z": self = .undo
        case "s": self = .seal
        case "f": self = .forget(Array(parts.dropFirst()))
        case "k", "t", "u":
            var marks: [Mark] = []
            var decision: PhotoDecision?
            for part in parts {
                switch part {
                case "k": decision = .kept
                case "t": decision = .trashed
                case "u": decision = nil
                default: marks.append(Mark(id: part, decision: decision))
                }
            }
            self = .set(marks)
        default: return nil
        }
    }
}

nonisolated struct DecisionChange: Equatable, Sendable {
    let marks: [Mark]
    let previous: [String: PhotoDecision]
    var ids: [String] { marks.map(\.id) }
}

nonisolated struct DecisionState: Equatable {
    static let undoLimit = 100
    private(set) var decisions: [String: PhotoDecision] = [:]
    private(set) var history: [DecisionChange] = []

    mutating func apply(_ entry: DecisionEntry) {
        switch entry {
        case .set(let marks):
            var previous: [String: PhotoDecision] = [:]
            for mark in marks {
                previous[mark.id] = decisions[mark.id]
                decisions[mark.id] = mark.decision
            }
            history.append(DecisionChange(marks: marks, previous: previous))
            if history.count > Self.undoLimit { history.removeFirst() }
        case .undo:
            guard let last = history.popLast() else { return }
            for id in last.ids { decisions[id] = last.previous[id] }
        case .forget(let ids):
            let gone = Set(ids)
            for id in ids { decisions[id] = nil }
            history = history.compactMap { change in
                let left = change.marks.filter { !gone.contains($0.id) }
                guard left.count != change.marks.count else { return change }
                return left.isEmpty ? nil : DecisionChange(marks: left, previous: change.previous.filter { !gone.contains($0.key) })
            }
        case .seal:
            history.removeAll()
        }
    }

    /// 같은 결정과 실행 취소 기록을 다시 만드는 가장 짧은 기록
    var compacted: [DecisionEntry] {
        var base = decisions
        for change in history.reversed() {
            for id in change.ids { base[id] = change.previous[id] }
        }
        let marks = base.sorted { $0.key < $1.key }.map { Mark(id: $0.key, decision: $0.value) }
        let grouped = marks.filter { $0.decision == .kept } + marks.filter { $0.decision == .trashed }
        return (grouped.isEmpty ? [] : [.set(grouped)]) + [.seal] + history.map { .set($0.marks) }
    }
}

nonisolated struct DecisionLog {
    static let compactAfter = 4000
    let url: URL

    /// 쓰다가 앱이 꺼졌다면 줄바꿈이 없는 마지막 줄은 끝나지 않은 기록이다.
    func read() throws -> (entries: [DecisionEntry], complete: Bool) {
        let text = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        guard let end = text.lastIndex(of: "\n") else { return ([], false) }
        return (text[..<end].split(separator: "\n").compactMap(DecisionEntry.init(line:)), text.hasSuffix("\n"))
    }

    /// 앱과 위젯이 읽고 쓰는 사이에 서로 끼어들지 않게 한다. 기록 파일은 통째로 바뀔 수 있어 옆 파일을 잠근다. 겹쳐 부르면 멈춘다.
    func locked<T>(_ body: () throws -> T) rethrows -> T {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let lock = Darwin.open(url.path + ".lock", O_CREAT | O_RDWR, 0o600)
        defer { if lock >= 0 { close(lock) } }
        if lock >= 0 { while flock(lock, LOCK_EX) != 0, errno == EINTR {} }
        return try body()
    }

    func replace(with entries: [DecisionEntry]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(entries.map { $0.line + "\n" }.joined().utf8).write(to: url, options: .atomic)
    }

    func append(_ entry: DecisionEntry) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((entry.line + "\n").utf8))
    }
}
