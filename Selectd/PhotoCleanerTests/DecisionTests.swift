import Foundation
import Testing
@testable import PhotoCleaner

/// 테스트마다 따로 쓰는 저장 위치. 앱의 실제 기록은 건드리지 않는다.
@MainActor
final class Sandbox {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/decisions.log")
    private let suite = UUID().uuidString
    let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suite)! }

    func open() -> DecisionManager { DecisionManager(url: url, defaults: defaults) }

    isolated deinit {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}

extension DecisionManager {
    var trashedIDs: Set<String> { Set(decisions.filter { $0.value == .trashed }.keys) }
}

/// 테스트에서 이미 본 것으로 치는 사진
@MainActor
func reviewed(_ ids: [String]) -> [ReviewedPhoto] {
    let seen = SeenPhotos()
    for id in ids { seen.show(id, hasPicture: true) }
    return seen.photos(picked: ids)
}

@Suite("결정 저장")
@MainActor
struct DecisionTests {
    @Test("결정과 실행 취소 기록이 재실행 뒤에도 남는다")
    func relaunch() {
        let box = Sandbox()
        let first = box.open()
        first.keep(["a"])
        first.trash(reviewed((0..<27).map { "cut\($0)" }))
        let second = box.open()
        #expect(second.decision(for: "a") == .kept)
        #expect(second.trashedIDs.count == 27)
        second.undo()
        #expect(second.trashedIDs.isEmpty)
        #expect(second.decision(for: "a") == .kept)
        let third = box.open()
        #expect(third.trashedIDs.isEmpty)
        third.undo()
        #expect(third.decisions.isEmpty)
        #expect(third.undo() == nil)
    }

    @Test("함께 정한 사진은 저마다 원래 결정으로 돌아간다")
    func mixedUndo() {
        let box = Sandbox()
        let manager = box.open()
        manager.keep(["was-kept"])
        manager.trash(reviewed(["was-trashed"]))
        manager.trash(reviewed(["was-kept", "was-trashed", "new"]))
        #expect(manager.trashedIDs == ["was-kept", "was-trashed", "new"])
        manager.undo()
        #expect(manager.decisions == ["was-kept": .kept, "was-trashed": .trashed])
        #expect(manager.trashedIDs == ["was-trashed"])
        #expect(box.open().state == manager.state)
    }

    @Test("이미 같은 결정은 실행 취소 기록을 늘리지 않는다")
    func unchanged() {
        let box = Sandbox()
        let manager = box.open()
        manager.keep(["a"])
        manager.keep(["a"])
        #expect(manager.state.history.count == 1)
    }

    @Test("예전 버전의 남김과 휴지통을 옮기고 미뤄 둔 사진은 다시 보여 주며 원래 값은 지우지 않는다")
    func migration() throws {
        let box = Sandbox()
        let old = ["kept/L0/001": "kept", "trashed/L0/001": "trashed", "later/L0/001": "later", "x": "undecided"]
        let data = try JSONEncoder().encode(old)
        box.defaults.set(data, forKey: DecisionManager.legacyKey)
        let manager = box.open()
        #expect(manager.decisions == ["kept/L0/001": .kept, "trashed/L0/001": .trashed])
        #expect(manager.lastChange == nil)
        #expect(box.defaults.data(forKey: DecisionManager.legacyKey) == data)
        manager.keep(["trashed/L0/001"])
        #expect(box.open().trashedIDs.isEmpty)
    }

    @Test("위젯과 함께 쓰는 자리로 기록을 한 번만 옮기고 예전 기록은 지우지 않는다")
    func movesLog() throws {
        let old = Sandbox()
        old.open().keep(["a"])
        old.open().trash(reviewed(["b"]))
        let before = try Data(contentsOf: old.url)
        let box = Sandbox()
        let moved = DecisionManager(url: box.url, previous: old.url, defaults: box.defaults)
        #expect(moved.decisions == ["a": .kept, "b": .trashed])
        #expect(moved.lastChange?.ids == ["b"])
        moved.undo()
        #expect(DecisionManager(url: box.url, previous: old.url, defaults: box.defaults).decisions == ["a": .kept])
        #expect(try Data(contentsOf: old.url) == before)
    }

    @Test("앱이 켜져 있는 동안 위젯에서 정한 사진을 돌아왔을 때 받아들인다")
    func widgetTaps() {
        let box = Sandbox()
        let app = box.open()
        app.keep(["a"])
        #expect(!app.refresh())
        let widget = box.open()
        widget.trash(reviewed(["b"]))
        #expect(app.refresh())
        #expect(app.decisions == ["a": .kept, "b": .trashed])
        app.undo()
        #expect(box.open().decisions == ["a": .kept])
    }

    @Test("앱이 모르는 사이 위젯에서 정해도 앱에서 되돌리면 앱에서 정한 사진만 돌아온다")
    func undoAfterWidget() {
        let box = Sandbox()
        let app = box.open()
        app.trash(reviewed(["app"]))
        box.open().trash(reviewed(["widget"]))
        #expect(app.undo()?.ids == ["app"])
        #expect(app.decisions == ["widget": .trashed])
        #expect(box.open().state == app.state)
    }

    @Test("위젯이 끼어든 뒤 여러 번 되돌려도 살린 사진이 다시 버려지지 않는다")
    func undoTwiceAfterWidget() {
        let box = Sandbox()
        let app = box.open()
        app.keep(["a"])
        app.trash(reviewed(["a", "b"]))
        box.open().keep(["widget"])
        #expect(app.undo()?.ids == ["a", "b"])
        #expect(app.decisions == ["a": .kept, "widget": .kept])
        #expect(app.undo()?.ids == ["widget"])
        #expect(app.decisions == ["a": .kept])
        #expect(app.undo()?.ids == ["a"])
        #expect(app.decisions.isEmpty)
        #expect(box.open().state == app.state)
    }

    @Test("위젯이 끼어든 뒤 되돌리다가 저장하지 못해도 위젯의 결정은 남는다")
    func failedUndoAfterWidget() throws {
        let box = Sandbox()
        let app = box.open()
        app.trash(reviewed(["app"]))
        box.open().keep(["widget"])
        let folder = box.url.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        let undone = app.undo()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        #expect(undone == nil)
        #expect(app.failure != nil)
        #expect(box.open().decisions == ["app": .trashed, "widget": .kept])
        #expect(app.undo()?.ids == ["widget"])
        #expect(box.open().decisions == ["app": .trashed])
        #expect(box.open().state == app.state)
    }

    @Test("기록을 통째로 바꿔 쓰면 크기가 같아도 알아챈다")
    func replacedLog() throws {
        let box = Sandbox()
        let app = box.open()
        app.keep(["a"])
        try DecisionLog(url: box.url).replace(with: [.seal, .set([Mark(id: "b", decision: .kept)])])
        #expect(app.refresh())
        #expect(app.decisions == ["b": .kept])
    }

    @Test("앱에서 먼저 정한 사진은 위젯이 덮지 않는다")
    func widgetKeepsAppDecision() {
        let box = Sandbox()
        let widget = box.open()
        box.open().keep(["a"])
        #expect(widget.trash(reviewed(["a"]), ifPending: true))
        #expect(widget.decisions == ["a": .kept])
        #expect(box.open().state == widget.state)
    }

    @Test("다른 쪽이 쓰는 동안에는 기다렸다가 그 결정까지 읽고 쓴다")
    func waitsForWidget() throws {
        let box = Sandbox()
        let app = box.open()
        let log = DecisionLog(url: box.url)
        for id in ["first", "second"] {
            let holding = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                log.locked {
                    holding.signal()
                    Thread.sleep(forTimeInterval: 0.3)
                    try? log.append(.set([Mark(id: id, decision: .trashed)]))
                }
            }
            holding.wait()
            if id == "first" { app.keep(["a"]) } else { #expect(box.open().decisions[id] == .trashed) }
        }
        #expect(app.trashedIDs == ["first"])
        #expect(app.refresh())
        #expect(app.decisions == ["a": .kept, "first": .trashed, "second": .trashed])
    }

    @Test("앱이 모르는 사이 위젯에서 정한 사진은 앱에서 다음 사진을 정할 때 함께 받아들인다")
    func decideAfterWidget() {
        let box = Sandbox()
        let app = box.open()
        app.keep(["a"])
        box.open().trash(reviewed(["b"]))
        app.keep(["c"])
        #expect(app.decisions == ["a": .kept, "b": .trashed, "c": .kept])
        #expect(app.trashedIDs == ["b"])
        #expect(box.open().state == app.state)
    }

    @Test("위젯이 쓰다가 끊긴 줄에 앱의 결정이 이어 붙지 않는다")
    func tornWidget() throws {
        let box = Sandbox()
        let app = box.open()
        app.keep(["a"])
        let handle = try FileHandle(forWritingTo: box.url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("t\thalf\t".utf8))
        try handle.close()
        app.keep(["b"])
        #expect(app.decisions == ["a": .kept, "b": .kept])
        #expect(box.open().state == app.state)
    }

    @Test("여럿이 함께 읽고 고쳐 써도 한 줄도 잃지 않는다")
    func lockedWrites() throws {
        let box = Sandbox()
        let log = DecisionLog(url: box.url)
        try log.replace(with: [.seal])
        DispatchQueue.concurrentPerform(iterations: 200) { step in
            log.locked {
                guard let entries = try? log.read().entries else { return }
                try? log.replace(with: entries + [.set([Mark(id: "s\(step)", decision: .kept)])])
            }
        }
        #expect(try log.read().entries.count == 201)
    }

    @Test("예전 기록을 읽지 못하면 알리고 원래 값을 남겨 둔 채 새 결정은 저장한다")
    func brokenMigration() {
        let box = Sandbox()
        box.defaults.set(Data("깨진 값".utf8), forKey: DecisionManager.legacyKey)
        let manager = box.open()
        #expect(manager.failure != nil)
        manager.keep(["a"])
        let again = box.open()
        #expect(again.failure == nil)
        #expect(again.decisions == ["a": .kept])
        #expect(box.defaults.data(forKey: DecisionManager.legacyKey) != nil)
    }

    @Test("쓰다가 끊긴 마지막 줄은 버리고 그 뒤 기록과 섞지 않는다")
    func tornWrite() throws {
        let box = Sandbox()
        box.open().keep(["a"])
        let handle = try FileHandle(forWritingTo: box.url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("t\thalf".utf8))
        try handle.close()
        let manager = box.open()
        #expect(manager.decisions == ["a": .kept])
        manager.trash(reviewed(["b"]))
        #expect(box.open().decisions == ["a": .kept, "b": .trashed])
    }

    @Test("사진 앱에서 지운 항목만 기록과 실행 취소에서 빠진다")
    func forget() {
        let box = Sandbox()
        let manager = box.open()
        manager.trash(reviewed(["gone", "stay"]))
        manager.forget(["gone"])
        #expect(manager.decisions == ["stay": .trashed])
        #expect(box.open().undo()?.ids == ["stay"])
    }

    @Test("기록을 줄여 써도 결정과 실행 취소 결과가 같다")
    func compaction() {
        var state = DecisionState()
        var random = SystemRandomNumberGenerator()
        for step in 0..<3_000 {
            let ids = (0..<Int.random(in: 1...4, using: &random)).map { _ in "s\(Int.random(in: 0..<300, using: &random))" }
            if step % 7 == 0 {
                state.apply(.undo)
            } else {
                state.apply(.set(Set(ids).map { Mark(id: $0, decision: [.kept, .trashed, nil].randomElement(using: &random)!) }))
            }
        }
        var copy = DecisionState()
        for entry in state.compacted { copy.apply(DecisionEntry(line: Substring(entry.line))!) }
        #expect(copy == state)
        for _ in 0..<DecisionState.undoLimit {
            state.apply(.undo)
            copy.apply(.undo)
        }
        #expect(copy.decisions == state.decisions)
    }

    @Test("기록을 줄이지 못해도 앞선 결정은 그대로 읽는다")
    func failedCompaction() throws {
        let box = Sandbox()
        let first = box.open()
        for step in 0..<(DecisionLog.compactAfter + 10) { step % 2 == 0 ? first.keep(["a\(step % 5)"]) : first.trash(reviewed(["a\(step % 5)"])) }
        let folder = box.url.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        let second = box.open()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        #expect(second.decisions == first.decisions)
        #expect(second.keep(["b"]))
        #expect(box.open().decisions["b"] == .kept)
    }

    @Test("이미 5만 장을 정한 뒤에도 200장을 1초 안에 저장한다")
    func scale() throws {
        let box = Sandbox()
        let old = Dictionary(uniqueKeysWithValues: (0..<50_000).map { ("\(UUID().uuidString)/L0/\($0)", "kept") })
        box.defaults.set(try JSONEncoder().encode(old), forKey: DecisionManager.legacyKey)
        let manager = box.open()
        #expect(manager.decisions.count == 50_000)
        let spent = ContinuousClock().measure {
            for index in 0..<200 { index % 5 == 0 ? manager.trash(reviewed(["new\(index)"])) : manager.keep(["new\(index)"]) }
        }
        #expect(spent < .seconds(1))
        let reopening = ContinuousClock().measure { #expect(box.open().decisions.count == 50_200) }
        #expect(reopening < .seconds(1))
    }
}
