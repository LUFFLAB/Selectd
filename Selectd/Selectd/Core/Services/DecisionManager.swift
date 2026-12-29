import Foundation

@Observable
@MainActor
final class DecisionManager {
    static let legacyKey = "photo_decisions"
    nonisolated static let group = "group.com.finn.photoCleaner"
    private(set) var state = DecisionState()
    private(set) var revision = 0
    private var trashed: Set<String> = []
    /// 저장하지 못한 이유. 화면에서 알린다.
    var failure: String?

    @ObservationIgnored private let log: DecisionLog
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let previous: URL?
    @ObservationIgnored private var writable = false
    /// 마지막으로 읽거나 쓴 기록의 크기와 파일 번호. 위젯이 덧붙이거나 줄여 썼는지 알아본다.
    @ObservationIgnored private var stamp: [Int]?

    var decisions: [String: PhotoDecision] { state.decisions }
    var lastChange: DecisionChange? { state.history.last }

    /// 앱과 위젯이 함께 쓰는 기록
    private static let shared = (FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) ?? .applicationSupportDirectory)
        .appending(path: "decisions.log")

    convenience init() {
        self.init(url: Self.shared, previous: .applicationSupportDirectory.appending(path: "decisions.log"))
    }

    /// 앱이 예전 기록을 옮기기 전에 위젯이 빈 기록을 만들면 앞선 결정을 잃는다.
    static func widget() -> DecisionManager? {
        FileManager.default.fileExists(atPath: shared.path) ? DecisionManager() : nil
    }

    /// previous는 위젯이 없던 버전이 기록을 두던 곳이다.
    init(url: URL, previous: URL? = nil, defaults: UserDefaults = .standard) {
        log = DecisionLog(url: url)
        self.previous = previous
        self.defaults = defaults
        open()
    }

    func decision(for id: String) -> PhotoDecision? { state.decisions[id] }

    /// 휴지통에 보이는 사진. 숫자도 화면도 여기서만 얻는다.
    /// 사진 앱에서 지웠거나 접근할 수 없는 사진의 기록은 남겨 두고 내놓지 않는다.
    func trashed(in assets: [String: some Any]) -> [String] { trashed.filter { assets[$0] != nil } }

    @discardableResult
    func keep(_ ids: [String], ifPending: Bool = false) -> Bool { set(.kept, for: ids, ifPending) }

    /// 보지 않은 사진은 버릴 수 없도록 SeenPhotos가 내준 사진만 받는다.
    @discardableResult
    func trash(_ photos: [ReviewedPhoto], ifPending: Bool = false) -> Bool { set(.trashed, for: photos.map(\.id), ifPending) }

    /// 함께 정한 사진은 실행 취소도 한 번에 한다. 저장하지 못하면 아무것도 바꾸지 않고 false를 돌려준다.
    private func set(_ decision: PhotoDecision, for ids: [String], _ ifPending: Bool) -> Bool {
        commit {
            let changed = ids.filter { ifPending ? state.decisions[$0] == nil : state.decisions[$0] != decision }.map { Mark(id: $0, decision: decision) }
            return changed.isEmpty ? [] : [.set(changed)]
        }
    }

    @discardableResult
    func undo() -> DecisionChange? {
        guard let last = state.history.last else { return nil }
        var found = false
        let saved = commit {
            // 그사이 위젯에서 다른 사진을 정했으면 거기까지 함께 되돌린 뒤 위젯의 결정만 다시 쌓는다.
            // 되돌린 일을 새 결정으로 덧붙이면 한 번 더 되돌릴 때 방금 살린 사진이 다시 버려진다.
            guard let place = state.history.lastIndex(of: last) else { return [] }
            found = true
            let later = state.history[(place + 1)...]
            return Array(repeating: .undo, count: later.count + 1) + later.map { .set($0.marks) }
        }
        return saved && found ? last : nil
    }

    /// 사진 앱에서 지운 뒤에만 부른다.
    func forget(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        _ = commit { [.forget(ids)] }
    }

    /// 위젯에서 정한 것이 있으면 다시 읽는다.
    func refresh() -> Bool {
        guard measured != stamp else { return false }
        open()
        return true
    }

    private var measured: [Int]? {
        guard let file = try? FileManager.default.attributesOfItem(atPath: log.url.path) else { return nil }
        return [file[.size], file[.systemFileNumber]].compactMap { $0 as? Int }
    }

    private func open() { log.locked(load) }

    /// 잠근 채로만 부른다.
    private func load() {
        writable = false
        do {
            var loaded = DecisionState()
            if let previous, previous != log.url, !FileManager.default.fileExists(atPath: log.url.path), FileManager.default.fileExists(atPath: previous.path) {
                try FileManager.default.createDirectory(at: log.url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(contentsOf: previous).write(to: log.url, options: .atomic)
            }
            if FileManager.default.fileExists(atPath: log.url.path) {
                let (entries, complete) = try log.read()
                for entry in entries { loaded.apply(entry) }
                state = loaded
                if !complete {
                    try log.replace(with: entries)
                } else if entries.count > DecisionLog.compactAfter {
                    // 줄이지 못해도 원래 기록이 온전하므로 그대로 쓴다.
                    try? log.replace(with: loaded.compacted)
                }
            } else {
                var entries = [DecisionEntry.seal]
                do { entries = try Self.migrated(from: defaults) } catch { failure = error.localizedDescription }
                try log.replace(with: entries)
                for entry in entries { loaded.apply(entry) }
            }
            state = loaded
            writable = true
            stamp = measured
        } catch {
            failure = error.localizedDescription
        }
        trashed = Set(state.decisions.filter { $0.value == .trashed }.keys)
        revision += 1
    }

    /// 예전 버전이 저장한 결정을 옮긴다. 미뤄 둔 사진은 다시 볼 사진으로 돌리고, 원래 값은 지우지 않는다.
    static func migrated(from defaults: UserDefaults) throws -> [DecisionEntry] {
        guard let data = defaults.data(forKey: legacyKey) else { return [.seal] }
        let old = try JSONDecoder().decode([String: String].self, from: data)
        var state = DecisionState()
        state.apply(.set(old.compactMap { id, value in
            PhotoDecision(rawValue: value).map { Mark(id: id, decision: $0) }
        }))
        state.apply(.seal)
        return state.compacted
    }

    /// 파일에 남긴 뒤에만 화면의 결정을 바꾼다.
    /// 앞선 결정을 읽지 못했거나, 쓰다가 실패했거나, 위젯이 덧붙였다면 다시 읽은 결정을 보고 무엇을 쓸지 정한다.
    private func commit(_ make: () -> [DecisionEntry]) -> Bool {
        let written: [DecisionEntry]? = log.locked {
            if !writable || measured != stamp { load() }
            guard writable else { return nil }
            let entries = make()
            if entries.isEmpty { return entries }
            do {
                // 여러 줄이 쓰이다 말면 위젯의 결정이 빠지므로 통째로 바꿔 쓴다.
                if entries.count > 1 { try log.replace(with: log.read().entries + entries) } else { try log.append(entries[0]) }
            } catch {
                // 줄이 쓰이다 말았을 수 있으므로 다음 결정 전에 파일을 다시 읽고 정리한다.
                writable = false
                failure = error.localizedDescription
                return nil
            }
            stamp = measured
            return entries
        }
        guard let written else { return false }
        for entry in written {
            let touched: [String]
            switch entry {
            case .set(let marks): touched = marks.map(\.id)
            case .forget(let ids): touched = ids
            case .undo: touched = state.history.last?.ids ?? []
            case .seal: touched = []
            }
            state.apply(entry)
            for id in touched {
                if state.decisions[id] == .trashed { trashed.insert(id) } else { trashed.remove(id) }
            }
        }
        if !written.isEmpty { revision += 1 }
        return true
    }
}
