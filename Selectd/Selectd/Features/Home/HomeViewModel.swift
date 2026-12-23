import Foundation
import Photos

@Observable
@MainActor
final class HomeViewModel {
    private enum LibraryEdit {
        case favorite
        case albums(AlbumAddition)
    }

    private struct Section {
        let range: Range<Int>
        let title: String
        let momentID: String?
    }

    private(set) var session: ReviewSession?
    private(set) var lastRevision = -1
    private var nextBatch = 0
    private var sections = [Section]()
    private var sectionIndex = 0
    private var section: Section? { sections.indices.contains(sectionIndex) ? sections[sectionIndex] : nil }
    private let photoService: any PhotoLibraryServiceProtocol
    private let decisionManager: DecisionManager
    private let reviewManager: ReviewRequestManager
    private var edits: [String: LibraryEdit] = [:]
    private(set) var recentAlbumIDs: [String] = []
    private(set) var photoItems: [PhotoItem] = []
    private var taps = TapHistory()
    var canGoBack: Bool { taps.canGoBack }

    private struct Step {
        let indices: [Int]
        let previous: [String: PhotoDecision]?
    }
    private var history = [Step]()
    @ObservationIgnored private var prefetched = [PHAsset]()
    private var reviewed = IndexSet()
    private var cursor = 0
    var currentCardIndex: Int { reviewed.count }
    private(set) var isLoading = false
    private(set) var isBusy = false
    var errorMessage: String?

    init(photoService: any PhotoLibraryServiceProtocol, decisionManager: DecisionManager, reviewManager: ReviewRequestManager) {
        self.photoService = photoService
        self.decisionManager = decisionManager
        self.reviewManager = reviewManager
    }

    var current: PhotoItem? {
        photoItems.indices.contains(cursor) ? photoItems[cursor] : nil
    }
    var isCompleted: Bool { current == nil }
    var title: String { section?.title ?? "" }
    var momentID: String? { section?.momentID }
    var position: Int { cursor - (section?.range.lowerBound ?? 0) }
    var count: Int { section?.range.count ?? 0 }
    var remaining: [PhotoItem] {
        guard let section else { return [] }
        return section.range.compactMap { isVisible($0) ? photoItems[$0] : nil }
    }
    private func isVisible(_ index: Int) -> Bool {
        index == cursor || !reviewed.contains(index)
    }

    var nextPhoto: PhotoItem? {
        nextPending.map { photoItems[$0] }
    }

    // Keep both tap neighbors mounted. The last swipe is a separate card for undo.
    var stagedPhotos: [PhotoItem] {
        guard let current else { return [] }
        var pages = [current]
        let next = nextPending
        if let next { pages.append(photoItems[next]) }
        if let back = previousPending, back != next { pages.append(photoItems[back]) }
        return pages
    }

    private var nextPending: Int? {
        taps.next(after: cursor, reviewed: reviewed, count: photoItems.count)
    }

    private var previousPending: Int? {
        taps.previous(before: cursor, reviewed: reviewed)
    }

    func reviewedCount(_ decision: PhotoDecision) -> Int {
        reviewed.count { decisionManager.getDecision(for: photoItems[$0].id) == decision }
    }

    private var hasPrevious: Bool {
        guard let step = history.last, let index = step.indices.first else { return false }
        if step.previous != nil { return lastRevision == decisionManager.revision }
        return decisionManager.decisionHistory.last?.assetID == photoItems[index].id
    }

    var canUndo: Bool { !isBusy && hasPrevious }
    var undoCount: Int? {
        guard let step = history.last, step.indices.count > 1 else { return nil }
        return step.indices.count
    }

    var previous: PhotoItem? {
        guard hasPrevious, let index = history.last?.indices.first else { return nil }
        var item = photoItems[index]
        item.decision = decisionManager.getDecision(for: item.id)
        return item
    }

    func show(_ id: String) {
        guard !isBusy, let index = section?.range.first(where: { photoItems[$0].id == id }),
              !reviewed.contains(index), cursor != index else { return }
        taps.jump()
        focus(index)
    }

    func browse(forward: Bool) {
        guard !isBusy else { return }
        if forward {
            guard let current, decisionManager.keepOnTap(current.id) else { return }
            lastRevision = decisionManager.revision
            reviewed.insert(cursor)
            focus(taps.advance(from: cursor, reviewed: reviewed, count: photoItems.count, tapped: true))
        } else if let target = taps.back(from: cursor, reviewed: reviewed, count: photoItems.count) {
            focus(target)
        }
    }

    struct Story: Identifiable {
        let id: Int
        let cover: PhotoItem
    }

    var hasOtherStories: Bool {
        guard let section else { return false }
        let pending = section.range.count - reviewed.count(in: section.range)
        return photoItems.count - reviewed.count > pending || session?.batch(at: nextBatch) != nil
    }

    var stories: [Story] {
        sections.indices.compactMap { index in
            let section = sections[index]
            guard let first = section.range.first(where: isVisible) else { return nil }
            return Story(id: index, cover: photoItems[first])
        }
    }

    func prepareStories(extend: Bool = false) {
        let end = (extend ? sections.count : sectionIndex + 1) + 5
        while sections.count < end {
            let count = photoItems.count
            loadAhead(from: count)
            if count == photoItems.count { break }
        }
    }

    func showStory(_ story: Story) {
        guard !isBusy, sections.indices.contains(story.id),
              let index = sections[story.id].range.first(where: { photoItems[$0].id == story.cover.id }),
              isVisible(index) else { return }
        taps.jump()
        focus(index)
    }

    func isCurrentStory(_ story: Story) -> Bool { story.id == sectionIndex }

    private func focus(_ index: Int) {
        cursor = index
        loadAhead(from: index)
        while sectionIndex > 0, cursor < sections[sectionIndex - 1].range.upperBound { sectionIndex -= 1 }
        while let section, cursor >= section.range.upperBound { sectionIndex += 1 }
        prefetchUpcomingImages()
    }

    func open(_ session: ReviewSession) {
        self.session = session
        lastRevision = decisionManager.revision
        nextBatch = 0
        sections.removeAll()
        sectionIndex = 0
        edits.removeAll()
        recentAlbumIDs.removeAll()
        photoItems.removeAll()
        history.removeAll()
        taps = TapHistory()
        reviewed.removeAll()
        focus(0)
    }

    func replaceUpcoming(with moments: [PendingMoment], library: [Moment]) {
        guard !isBusy else { return }
        session = ReviewSession(moments: moments[...])
        nextBatch = 0
        var missing = Set(reviewed.map { photoItems[$0].id })
        if !missing.isEmpty {
            missing.subtract(library.lazy.flatMap(\.ids))
        }
        if !missing.isEmpty {
            decisionManager.discardHistory(for: missing)
            for id in missing { edits[id] = nil }
        }
        var retained = [PhotoItem]()
        var remap = [Int: Int]()
        sections = sections.compactMap { section in
            let start = retained.count
            for index in section.range where reviewed.contains(index) && !missing.contains(photoItems[index].id) {
                remap[index] = retained.count
                retained.append(photoItems[index])
            }
            guard start < retained.count else { return nil }
            return Section(range: start..<retained.count, title: section.title, momentID: section.momentID)
        }
        history = history.compactMap { step in
            let indices = step.indices.compactMap { remap[$0] }
            guard !indices.isEmpty else { return nil }
            return Step(indices: indices, previous: step.previous?.filter { !missing.contains($0.key) })
        }
        taps.regroup(using: remap)
        photoItems = retained
        reviewed = IndexSet(integersIn: retained.indices)
        sectionIndex = sections.count
        focus(retained.count)
    }

    private func loadAhead(from start: Int) {
        while photoItems.count - start - reviewed.count(in: start..<photoItems.count) < 8,
              let batch = session?.batch(at: nextBatch) {
            nextBatch += 1
            let start = photoItems.count
            for asset in batch.assets where asset.mediaType == .image {
                let decision = decisionManager.getDecision(for: asset.localIdentifier)
                if decision == .undecided || decision == .later {
                    photoItems.append(PhotoItem(asset: asset, decision: decision))
                }
            }
            if photoItems.count > start {
                var lower = start
                if let id = batch.momentID, let last = sections.last, last.momentID == id {
                    lower = sections.removeLast().range.lowerBound
                }
                sections.append(Section(range: lower..<photoItems.count, title: batch.title, momentID: batch.momentID))
            }
        }
    }

    func loadPhotos() async {
        isLoading = true
        defer { isLoading = false }
        await photoService.fetchPhotos(from: nil)
        open(ReviewSession(photos: photoService.assets, title: ""))
    }

    func decide(_ action: SwipeAction, for id: String) {
        guard !isBusy, current?.id == id else { return }
        advance(action.decision)
    }

    func handleFavorite() {
        guard !isBusy, let current else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                if try await photoService.setFavorite(true, for: current.asset) {
                    edits[current.id] = .favorite
                }
                advance(.kept)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func addToAlbum(_ album: AlbumDestination, for id: String) {
        guard !isBusy, let photo = current, photo.id == id,
              case .existing(let albumID) = album.id, recentAlbumIDs.contains(albumID)
        else { return }
        let sessionID = session?.id
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                let addition = try await photoService.add([photo.asset], to: [album])
                guard session?.id == sessionID else { return }
                didAddToAlbums(addition)
            } catch {
                guard session?.id == sessionID else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    func didAddToAlbums(_ addition: AlbumAddition) {
        guard let id = current?.id else { return }
        let added = addition.assetIDsByAlbumID.filter { $0.value.contains(id) }.keys.sorted()
        guard !added.isEmpty else { return }
        let previous = recentAlbumIDs.filter { !added.contains($0) }
        recentAlbumIDs = Array((added + previous).prefix(2))
        edits[id] = .albums(addition)
        advance(.kept)
    }

    func undo(completion: @escaping () -> Void = {}) {
        guard canUndo, let step = history.last, let index = step.indices.first else {
            completion()
            return
        }
        if let snapshot = step.previous {
            decisionManager.restore(snapshot, ifCurrent: lastRevision)
            lastRevision = decisionManager.revision
            history.removeLast()
            for item in step.indices where snapshot[photoItems[item].id] != .kept { reviewed.remove(item) }
            taps.jump()
            focus(index)
            completion()
            return
        }
        let previous = photoItems[index]
        isBusy = true
        Task {
            defer {
                isBusy = false
                completion()
            }
            do {
                switch edits[previous.id] {
                case .favorite: _ = try await photoService.setFavorite(false, for: previous.asset)
                case .albums(let addition): try await photoService.undo(addition)
                case nil: break
                }
                guard decisionManager.decisionHistory.last?.assetID == previous.id else { return }
                _ = decisionManager.undoLastDecision()
                lastRevision = decisionManager.revision
                edits[previous.id] = nil
                history.removeLast()
                if decisionManager.getDecision(for: previous.id) != .kept { reviewed.remove(index) }
                taps.jump()
                focus(index)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func trashSelection(_ ids: Set<String>) {
        guard !isBusy, lastRevision == decisionManager.revision, let section, !ids.isEmpty else { return }
        var indices = section.range.filter { ids.contains(photoItems[$0].id) && isVisible($0) }
        guard indices.count == ids.count else { return }
        if let anchor = indices.firstIndex(of: cursor) { indices.swapAt(0, anchor) }
        let changes = Dictionary(uniqueKeysWithValues: ids.map { ($0, PhotoDecision.trashed) })
        let previous = decisionManager.apply(changes)
        remember(Step(indices: indices, previous: previous))
        lastRevision = decisionManager.revision
        for index in indices { reviewed.insert(index) }
        loadAhead(from: cursor)
        taps.jump()
        if indices.contains(cursor) { focus(nextPending ?? photoItems.count) }
    }

    private func advance(_ decision: PhotoDecision) {
        guard let current else { return }
        decisionManager.recordDecision(for: current.id, decision: decision)
        lastRevision = decisionManager.revision
        remember(Step(indices: [cursor], previous: nil))
        reviewed.insert(cursor)
        if decision != .later { reviewManager.recordSwipe() }
        focus(taps.advance(from: cursor, reviewed: reviewed, count: photoItems.count, tapped: false))
    }

    private func remember(_ step: Step) {
        history.append(step)
        while history.count > decisionManager.maxUndoCount {
            for index in history.removeFirst().indices { edits[photoItems[index].id] = nil }
        }
    }

    private func prefetchUpcomingImages() {
        let upcoming = photoItems.indices.dropFirst(cursor + 2).lazy
            .filter { !self.reviewed.contains($0) }.prefix(5)
        let assets = upcoming.map { self.photoItems[$0].asset }
        let newIDs = Set(assets.map(\.localIdentifier))
        let oldIDs = Set(prefetched.map(\.localIdentifier))
        let expired = prefetched.filter { !newIDs.contains($0.localIdentifier) }
        let added = assets.filter { !oldIDs.contains($0.localIdentifier) }
        if !expired.isEmpty { photoService.stopPrefetchingImages(for: expired, targetSize: Self.prefetchTargetSize) }
        if !added.isEmpty { photoService.prefetchImages(for: Array(added), targetSize: Self.prefetchTargetSize) }
        prefetched = Array(assets)
    }

    private static let prefetchTargetSize = CGSize(width: 1170, height: 1800)
}
