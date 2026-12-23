@testable import PhotoCleaner
import Foundation
import Testing

@Suite("촬영 묶음과 나중에")
struct MomentTests {
    private let origin = Date(timeIntervalSince1970: 1_766_000_000)

    private func shot(_ id: Int, _ seconds: Int, screen: Bool = false) -> Moment.Shot {
        .init(id: String(id), date: origin.addingTimeInterval(TimeInterval(seconds)), screenshot: screen)
    }

    @Test func twoHundredPhotosStaySmallAndComplete() {
        let photos = (0..<200).map { shot($0, $0) }
        let result = Moment.plan(photos)
        #expect(result.count == 17)
        #expect(result.allSatisfy { (11...12).contains($0.ids.count) })
        #expect(result.flatMap(\.ids) == photos.reversed().map(\.id))
    }

    @Test func separatesEventsAndScreenshots() {
        let photos = (0..<6).map { shot($0, $0 < 3 ? $0 : $0 + 3600) }
        let result = Moment.plan(photos + [shot(6, 2, screen: true), .init(id: "missing", date: nil, screenshot: false)])
        #expect(result.count == 4)
        #expect(result.first?.ids == ["5","4","3"])
        #expect(result.contains { $0.ids == ["2","1","0"] })
        #expect(result.first(where: \.screenshot)?.ids == ["6"])
        #expect(result.last?.ids == ["missing"])
    }

    @Test func sparseDaysAreGroupedAndDoNotCrossMonths() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let first = calendar.date(from: DateComponents(year: 2025, month: 1, day: 18))!
        let input = (0..<25).map { index in
            Moment.Shot(id: String(index), date: first.addingTimeInterval(Double(index) * 86400), screenshot: false)
        }
        let plan = Moment.plan(input, calendar: calendar)
        #expect(plan.count == 3)
        #expect(plan.map(\.ids.count) == [11, 7, 7])
    }

    @Test @MainActor func skipSurvivesRelaunchAndKeepsGroupMembership() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let original = DecisionManager(defaults: defaults)
        original.recordDecision(for: "video", decision: .later)
        let group = SimilarPhotoGroup(ids: ["a", "b", "c"], suggestedID: "c")
        _ = original.applyComparison(.later(group))
        let resumed = DecisionManager(defaults: defaults)
        #expect(resumed.getDecision(for: "video") == .later)
        #expect(resumed.groupsForLater(among: ["a", "b", "c"]) == [group])
        #expect(resumed.groupsForLater(among: ["a","b"]).first?.suggestedID == "a")
        #expect(resumed.getTrashedAssetIDs().isEmpty)
        resumed.recordDecision(for: "video", decision: .kept)
        #expect(resumed.undoLastDecision() == "video")
        #expect(resumed.getDecision(for: "video") == .later)
        let subset = try #require(resumed.groupsForLater(among: ["a", "b"]).first)
        _ = resumed.applyComparison(.later(subset))
        #expect(resumed.groupsForLater(among: ["a", "b", "c"]) == [group])
        resumed.resetAllDecisions()
        #expect(DecisionManager(defaults: defaults).decisions.isEmpty)
    }

    @Test @MainActor func comparisonUndoRestoresGroupingAndDoesNotOverwriteNewerDecisions() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let manager = DecisionManager(defaults: defaults)
        let group = SimilarPhotoGroup(ids: ["a", "b"], suggestedID: "a")
        let undo = manager.applyComparison(.later(group))
        #expect(manager.restoreComparison(undo))
        manager.recordDecision(for: "a", decision: .later)
        manager.recordDecision(for: "b", decision: .later)
        #expect(manager.groupsForLater(among: ["a","b"]).isEmpty)
        #expect(!manager.restoreComparison(undo))
        #expect(manager.getDecision(for: "a") == .later)
        #expect(DecisionManager(defaults: defaults).groupsForLater(among: ["a","b"]).isEmpty)
    }
}
