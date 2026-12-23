import Foundation
import Testing
@testable import PhotoCleaner

@Suite("Sorting a group")
@MainActor
struct OrganizationTests {
    @Test func choosingEitherPhotoKeepsItAndStagesOnlyItsNeighbor() throws {
        let comparison = try #require(Comparison(ids: ["a", "b"], suggested: "a", favorites: []))
        #expect(comparison.finalDecision(keeping: "a") == ["a": .kept, "b": .trashed])
        #expect(comparison.finalDecision(keeping: "b") == ["a": .trashed, "b": .kept])
        #expect(comparison.keepAll == ["a": .kept, "b": .kept])
        #expect(comparison.finalDecision(keeping: "other") == nil)
    }

    @Test func eachCandidateAppearsBeforeAnyDiscardAndWinnerStaysOnItsSide() throws {
        var comparison = try #require(Comparison(ids: ["a", "b", "c", "d"], suggested: "c", favorites: []))
        comparison.advance(keeping: "c")
        #expect(!comparison.canStepBack)
        #expect(comparison.finalDecision(keeping: "a") == nil)
        comparison.advance(keeping: "b")
        #expect(comparison.pair == .init(first: "c", second: "b"))
        #expect(comparison.finalDecision(keeping: "b") == nil)
        comparison.advance(keeping: "c")
        #expect(comparison.pair == .init(first: "c", second: "d"))
        #expect(comparison.finalDecision(keeping: "b") == nil)
        #expect(comparison.finalDecision(keeping: "d") == ["a": .trashed, "b": .trashed, "c": .trashed, "d": .kept])
        comparison.stepBack()
        #expect(comparison.pair == .init(first: "c", second: "b"))
        comparison.stepBack()
        #expect(comparison.pair == .init(first: "a", second: "b"))
        #expect(!comparison.canStepBack)
    }

    @Test func undoWalksAcrossGroupsAndStopsAtUnrelatedChanges() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let decisions = DecisionManager(defaults: defaults)
        var history = DecisionManager.ComparisonHistory()
        let group = SimilarPhotoGroup(ids: ["a", "b"], suggestedID: "b")
        history.record(.later(group), in: decisions)
        history.record(.decide(["c": .kept, "d": .trashed]), in: decisions)
        history.record(.decide(["e": .kept, "f": .kept]), in: decisions)
        #expect(history.undo(in: decisions) == true)
        #expect(decisions.getDecision(for: "f") == .undecided)
        #expect(history.undo(in: decisions) == true)
        #expect(decisions.getTrashedAssetIDs().isEmpty)
        #expect(decisions.groupsForLater(among: ["a", "b"]) == [group])
        #expect(history.undo(in: decisions) == true)
        #expect(history.undo(in: decisions) == false)
        #expect(decisions.decisions.isEmpty)
        history.record(.decide(["x": .kept, "y": .trashed]), in: decisions)
        decisions.batchRestore(assetIDs: ["y"])
        history.record(.later(group), in: decisions)
        #expect(history.undo(in: decisions) == true)
        #expect(history.undo(in: decisions) == false)
        #expect(decisions.getDecision(for: "x") == .kept)
        #expect(decisions.getDecision(for: "y") == .undecided)
    }

    @Test func multiplePicksStartWithCurrentWinnerAndFavoritesAfterUndo() throws {
        var group = try #require(Comparison(ids: ["a", "b", "c", "d"], suggested: "a", favorites: ["d"]))
        group.advance(keeping: "b")
        group.advance(keeping: "c")
        #expect(group.kept == ["c", "d"])
        group.stepBack()
        #expect(group.kept == ["b", "d"])
        group.stepBack()
        #expect(group.kept == ["a", "d"])
        group.selectAll(false)
        #expect(group.decisions.isEmpty)
        group.selectAll(true)
        #expect(group.decisions == group.keepAll)
    }

    @Test func compareKeepsFavoritesAndMoreThanOneShot() throws {
        var picks = try #require(Comparison(ids: ["one", "two", "three", "four"], suggested: "one", favorites: ["two", "other"]))
        #expect(picks.kept == ["one", "two"])
        picks.toggle("three")
        picks.toggle("unknown")
        #expect(picks.decisions == ["one": .kept, "two": .kept, "three": .kept, "four": .trashed])
        picks.toggle("one")
        picks.toggle("two")
        picks.toggle("three")
        #expect(picks.decisions.isEmpty)
        picks.keepOnly("four")
        #expect(picks.kept == ["four"])
        #expect(picks.decisions["one"] == .trashed)
    }

    @Test func invalidGroupsNeverProduceDecisions() {
        #expect(Comparison(ids: ["a", "a"], suggested: "a", favorites: []) == nil)
        #expect(Comparison(ids: ["a", "b"], suggested: "c", favorites: []) == nil)
    }

    @Test func oldGridUndoCannotOverwriteALaterDecision() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let manager = DecisionManager(defaults: defaults)
        let undo = manager.apply(["a": .trashed])
        let revision = manager.revision
        manager.batchRestore(assetIDs: ["a"])
        manager.recordDecision(for: "a", decision: .kept)
        manager.restore(undo, ifCurrent: revision)
        #expect(manager.getDecision(for: "a") == .kept)
        #expect(manager.canUndo)
    }

    @Test func restoreAndUndoHaveSeparateScopes() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let manager = DecisionManager(defaults: defaults)
        manager.recordDecision(for: "before", decision: .kept)
        let batch = manager.apply(["one": .kept, "two": .trashed, "before": .trashed])
        let persisted = DecisionManager(defaults: defaults)
        #expect(Set(persisted.getTrashedAssetIDs()) == ["two", "before"])
        #expect(persisted.getDecision(for: "one") == .kept)
        #expect(!manager.canUndo)
        manager.restore(batch, ifCurrent: manager.revision)
        #expect(manager.getDecision(for: "before") == .kept)
        #expect(manager.getDecision(for: "one") == .undecided)
        #expect(manager.getTrashedAssetIDs().isEmpty)
        manager.recordDecision(for: "two", decision: .trashed)
        manager.batchRestore(assetIDs: ["two"])
        #expect(!manager.canUndo)
        #expect(DecisionManager(defaults: defaults).getDecision(for: "two") == .undecided)
    }
}
