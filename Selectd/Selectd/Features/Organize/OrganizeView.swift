import Photos
import PhotosUI
import SwiftUI

struct OrganizeView: View {
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(PermissionManager.self) private var permission
    @AppStorage("active_moment") private var activeMoment = ""
    @Environment(ReviewRequestManager.self) private var reviews
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("home_current_photo") private var cursor = ""
    @State private var deck: HomeViewModel?
    @State private var deckMoments: [Moment] = []
    let browsing: Bool
    @Binding var tab: PhotoTab
    private var active: Bool { tab == (browsing ? .picks : .organize) }
    @State private var single: PhotoItem?
    @State private var session: ReviewSession?
    @State private var compare: ComparisonBatch?
    @State private var clips: ReviewBatch?
    @State private var grid: ReviewBatch?
    @State private var deletion: ReviewBatch?
    @State private var selecting = false
    @State private var selection = MomentSelection()
    @AppStorage("haptic_enabled") private var hapticEnabled = true
    @State private var settings = false
    @State private var dates = false
    @State private var filing: ReviewBatch?
    @State private var edit: BulkEdit?
    @State private var undoing = false
    @State private var error: String?

    private struct BulkEdit {
        let addition: AlbumAddition?
        let previous: [String: PhotoDecision]
        let revision: Int
        let anchor: String?

        var message: String {
            if let addition {
                return String(format: String(localized: "library.added"), addition.albumCount)
            }
            return String(format: String(localized: "library.trashed"), previous.count)
        }
    }

    @State private var month: Date?
    @State private var groups: [SimilarPhotoGroup] = []
    @State private var scanner = SimilarPhotoScanner()
    @State private var library: PendingLibrary?

    private struct Refresh: Equatable {
        let assets: Int
        let decisions: Int
    }

    private var watchingVideos: Bool {
        !browsing && deck?.current == nil && library?.videos.isEmpty == false
    }

    private var refresh: Refresh? {
        guard active, photos.hasLoaded, deck?.isBusy != true, session == nil, compare == nil, clips == nil,
              !watchingVideos else { return nil }
        return Refresh(assets: photos.contentRevision, decisions: decisions.revision)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let library {
                    if browsing {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                if !selecting { collections(library) }
                                dashboard(library)
                                if library.moments.isEmpty {
                                    ContentUnavailableView("sort.finished", systemImage: "checkmark.circle")
                                        .padding(.top, 80)
                                }
                            }
                                .frame(maxWidth: 760)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .toolbar(selecting ? .hidden : .visible, for: .tabBar)
                        .refreshable { photos.refresh() }
                    } else {
                        desk(library)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        .toolbar(browsing ? .visible : .hidden, for: .tabBar)
                }
            }
            .background(Color.canvas)
            .safeAreaInset(edge: .top, spacing: 0) {
                if selecting {
                    HStack {
                        if selection.isEmpty {
                            Text("moments.select")
                        } else {
                            Text(String(format: String(localized: "sort.groupCount"), selection.order.count, selection.photoCount))
                                .contentTransition(.numericText())
                        }
                        Spacer()
                        Button("common.cancel", action: clearSelection)
                            .font(.subheadline.weight(.semibold)).buttonStyle(.glass)
                    }
                    .font(.title2.bold())
                    .padding(.horizontal, 20).padding(.vertical, 9)
                    .background(Color.canvas)
                } else if browsing, let library {
                    sectionHeader(for: library.moments)
                        .frame(maxWidth: 760)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.canvas)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selecting, !selection.isEmpty, let library {
                    BatchActions(selected: selection.selected(in: library.moments)) {
                        let chosen = selection.selected(in: library.moments)
                        guard !chosen.isEmpty else { return }
                        session = ReviewSession(moments: chosen[...])
                        clearSelection()
                    } file: {
                        let chosen = selection.selected(in: library.moments)
                        guard !chosen.isEmpty else { return }
                        filing = ReviewBatch(assets: chosen.flatMap(\.assets), title: String(localized: "moments.picks"))
                    } trash: {
                        let assets = selection.selected(in: library.moments).flatMap(\.assets)
                        guard !assets.isEmpty else { return }
                        deletion = ReviewBatch(assets: assets, title: String(localized: "moments.selectedPhotos"))
                    }
                } else if !selecting, let edit, edit.revision == decisions.revision {
                    HStack {
                        Text(edit.message)
                        Spacer()
                        Button { undo(edit) } label: {
                            Text("home.action.undo")
                                .fontWeight(.semibold)
                                .frame(minWidth: 72, minHeight: 46)
                                .contentShape(Rectangle())
                        }
                    }
                    .font(.subheadline)
                    .padding(.leading, 18)
                    .padding(.trailing, 9)
                    .padding(.vertical, 4)
                    .glassEffect()
                    .padding(.horizontal, 18)
                }
            }
            .disabled(undoing)
            .photoError($error)
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.selection, trigger: selection.order) { _, _ in hapticEnabled }
            .sheet(item: $deletion) { batch in
                BulkDeleteSheet(batch: batch, selected: browsing) { ids in
                    trash(ids, in: batch)
                }
            }
            .sheet(item: $grid) { batch in
                NavigationStack {
                    PhotoGrid(title: batch.title, assets: batch.assets)
                        .toolbar { Button("common.done") { grid = nil } }
                }
            }
            .sheet(item: $filing) { batch in
                AlbumPickerSheet(assets: batch.assets) { addition in
                    let changes = Dictionary(uniqueKeysWithValues: batch.assets.map { ($0.localIdentifier, PhotoDecision.kept) })
                    let previous = decisions.apply(changes)
                    edit = BulkEdit(addition: addition, previous: previous, revision: decisions.revision, anchor: nil)
                    clearSelection()
                    filing = nil
                }
            }
            .sheet(item: $single) { photo in
                AlbumPickerSheet(assets: [photo.asset]) { addition in
                    if deck?.current?.id == photo.id { deck?.didAddToAlbums(addition) }
                    single = nil
                }
            }
            .sheet(isPresented: $settings) { SettingsView() }
            .fullScreenCover(item: $session) { HomeView(session: $0) }
            .fullScreenCover(item: $clips) { ClipDeckView(assets: $0.assets) }
            .fullScreenCover(item: $compare) { CompareView(batch: $0) }
            .task(id: refresh) {
                guard let refresh else { return }
                let result = await PendingLibrary.load(photos.assets, moments: photos.moments, filed: photos.filedIDs,
                                                       decisions: decisions.decisions, active: activeMoment, resume: cursor)
                guard !Task.isCancelled else { return }
                if let month, !result.moments.contains(where: { $0.source.month == month }) { self.month = nil }
                if !selection.isEmpty {
                    let selected = result.moments.filter { selection.number(of: $0.id) != nil }
                    selection.reconcile(Dictionary(uniqueKeysWithValues: selected.map {
                        ($0.id, Set($0.assets.map(\.localIdentifier)))
                    }))
                    if selection.isEmpty { selecting = false }
                }
                library = result
                if result.moments.isEmpty { clearSelection() }
                guard !browsing else { return }
                if let deck, deck.lastRevision == refresh.decisions {
                    if deckMoments != photos.moments {
                        deck.replaceUpcoming(with: result.moments, library: photos.moments)
                    }
                } else {
                    let next = HomeViewModel(photoService: photos, decisionManager: decisions, reviewManager: reviews)
                    next.open(ReviewSession(moments: result.moments[...]))
                    deck = next
                }
                deckMoments = photos.moments
            }
            .onChange(of: active) { _, active in
                if !active && watchingVideos { library = nil }
            }
            .onChange(of: deck?.current?.id) { _, id in
                cursor = id ?? ""
            }
            .task(id: browsing && active ? photos.contentRevision : nil) {
                guard browsing, active, photos.hasLoaded else { return }
                await scan(photos.assets)
            }
        }
    }

    private func trash(_ selected: Set<String>, in batch: ReviewBatch, revisiting: String? = nil) {
        deletion = nil
        let ids = selected.intersection(batch.assets.map(\.localIdentifier)).filter { id in
            let decision = decisions.getDecision(for: id)
            if decision == .kept { return id == revisiting && deck?.lastRevision == decisions.revision }
            return decision == .undecided && library?.byID[id] != nil
        }
        guard !ids.isEmpty else { return }
        let previous = decisions.apply(Dictionary(uniqueKeysWithValues: ids.map { ($0, PhotoDecision.trashed) }))
        edit = BulkEdit(addition: nil, previous: previous, revision: decisions.revision, anchor: deck?.current?.id)
        clearSelection()
    }

    private func undo(_ edit: BulkEdit) {
        guard edit.revision == decisions.revision else { return }
        undoing = true
        Task {
            defer { undoing = false }
            do {
                if let addition = edit.addition { try await photos.undo(addition) }
                if let anchor = edit.anchor { cursor = anchor }
                if watchingVideos { library = nil }
                decisions.restore(edit.previous, ifCurrent: edit.revision)
                self.edit = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func scan(_ stills: [PHAsset]) async {
        let candidates = stills.lazy.filter { $0.mediaType == .image && !$0.mediaSubtypes.contains(.photoScreenshot) }
        let result = await scanner.scan(Array(candidates.prefix(3_000)))
        if !Task.isCancelled { groups = result }
    }

    private func clearSelection() {
        selection = MomentSelection()
        selecting = false
    }

    @ViewBuilder
    private func dashboard(_ library: PendingLibrary) -> some View {
        let moments = library.moments
        let active = month.map { selected in moments.filter { $0.source.month == selected } } ?? moments

        LazyVGrid(columns: [.init(.adaptive(minimum: 146, maximum: 240), spacing: 14)], spacing: 24) {
            ForEach(active) { moment in
                Button {
                    if selecting { selection.toggle(moment) }
                    else if let start = active.firstIndex(where: { $0.id == moment.id }) {
                        session = ReviewSession(moments: active[start...])
                    }
                } label: {
                    MomentStack(moment: moment, selecting: selecting, number: selection.number(of: moment.id))
                }
                .buttonStyle(StackPressStyle())
                .contextMenu {
                    if !selecting {
                        Button("moments.addSelection", systemImage: "square.stack") {
                            selecting = true
                            selection.toggle(moment)
                        }
                        Button("library.add", systemImage: "folder.badge.plus") {
                            filing = ReviewBatch(assets: moment.assets, title: moment.title)
                        }
                        Button("moments.grid", systemImage: "square.grid.2x2") {
                            grid = ReviewBatch(assets: moment.assets, title: moment.title)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, selecting ? 14 : 0)
    }

    private func history(_ count: Int) -> some View {
        NavigationLink {
            LaterView()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "clock.arrow.circlepath")
                if count > 0 {
                    Text(count > 99 ? "99+" : String(count))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: count)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("moments.later")
        .accessibilityValue(itemCount(count))
    }

    private func deckActions(_ library: PendingLibrary) -> some View {
        HStack(spacing: 2) {
            if library.laterCount > 0 {
                history(library.laterCount)
            }
            Menu {
                if !library.videos.isEmpty {
                    Button("media.videos", systemImage: "play.rectangle") {
                        clips = ReviewBatch(assets: library.videos, title: String(localized: "media.videos"))
                    }
                }
                Button("tab.library", systemImage: "photo.on.rectangle.angled") { tab = .library }
                Button("tab.trash", systemImage: "trash") { tab = .trash }
                Divider()
                if permission.photoStatus == .limited { LimitedLibraryButton() }
                Button("tab.settings", systemImage: "gearshape") { settings = true }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("common.more")
        }
    }

    private var emptyHeader: some View {
        HStack(spacing: 10) {
            SelectdWordmark(size: 25)
            Spacer(minLength: 0)
            history(library?.laterCount ?? 0)
                .padding(.horizontal, 5)
                .glassEffect(.regular.interactive(), in: .capsule)
            Button { settings = true } label: {
                Image(systemName: "gearshape").frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("tab.settings")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private func overview(for deck: HomeViewModel) -> DeckOverview {
        DeckOverview {
            guard let asset = deck.current?.asset else { return nil }
            return library?.day(containing: asset)
        } focus: { id, batch in
            guard let library, library.byID[id] != nil, decisions.getDecision(for: id) == .undecided else { return }
            let ordered = library.continuing(from: id, in: batch)
            deck.replaceUpcoming(with: ordered, library: photos.moments)
        } trash: { ids, batch in
            trash(ids, in: batch, revisiting: deck.current?.id)
        }
    }

    private func desk(_ library: PendingLibrary) -> some View {
        Group {
            if let deck, deck.current != nil {
                PrintDeck(model: deck, file: { single = $0 }, close: { tab = .picks },
                          canPreview: active && single == nil && clips == nil && !settings && deletion == nil,
                          overview: overview(for: deck), nextVideo: library.videos.first,
                          actions: deckActions(library))
                    .toolbar(.hidden, for: .tabBar)
            } else if !library.videos.isEmpty {
                ClipDeckView(assets: library.videos, prior: videoBoundaryUndo, backToPhotos: lastTappedPhoto,
                             exit: { tab = .picks })
                    .toolbar(.hidden, for: .tabBar)
            } else {
                VStack(spacing: 10) {
                    emptyHeader
                    ContentUnavailableView {
                        if photos.assets.isEmpty {
                            Label("home.empty.noPhotos", systemImage: "photo")
                        } else {
                            Label("sort.finished", systemImage: "checkmark.circle")
                        }
                    }
                    .modifier(LastPhotoUndo(previous: deck?.previous, back: lastTappedPhoto) { deck?.undo() })
                    if permission.photoStatus == .limited {
                        LimitedLibraryButton().buttonStyle(.glass)
                    }
                }
                .frame(maxWidth: 600)
            }
        }
        .photoError(Binding(get: { deck?.errorMessage }, set: { deck?.errorMessage = $0 }))
    }

    private var lastTappedPhoto: (() -> Void)? {
        guard let deck, deck.canGoBack else { return nil }
        return { deck.browse(forward: false) }
    }

    private var videoBoundaryUndo: DeckUndo? {
        guard let deck, let previous = deck.previous else { return nil }
        return DeckUndo(photo: previous, count: deck.undoCount, action: deck.undo)
    }

    @ViewBuilder
    private func collections(_ library: PendingLibrary) -> some View {
        let similar = groups.compactMap { group -> SimilarPhotoGroup? in
            let ids = group.ids.filter { library.byID[$0] != nil }
            guard ids.count > 1 else { return nil }
            return SimilarPhotoGroup(ids: ids, suggestedID: ids.contains(group.suggestedID) ? group.suggestedID : ids[0])
        }
        let covers = [
            similar.isEmpty ? nil : CollectionCover.Kind.similar,
            library.videos.isEmpty ? nil : .movies,
            library.photos.count < 2 ? nil : .shuffle,
            library.unfiled.isEmpty ? nil : .unfiled,
            library.screenshots.isEmpty ? nil : .screenshots
        ].compactMap { $0 }
        if !covers.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(covers, id: \.self) { kind in
                        cover(kind, in: library, similar: similar)
                    }
                }
                .buttonStyle(StackPressStyle())
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func cover(_ kind: CollectionCover.Kind, in library: PendingLibrary,
                       similar: [SimilarPhotoGroup]) -> some View {
        switch kind {
        case .similar:
            if let first = similar.first {
                Button {
                    compare = ComparisonBatch(groups: similar, assets: library.byID)
                } label: {
                    CollectionCover(kind: kind, samples: first.ids.prefix(2).compactMap { library.byID[$0] },
                                    count: similar.count)
                }
            }
        case .movies:
            Button { clips = ReviewBatch(assets: library.videos, title: String(localized: "media.videos")) } label: {
                CollectionCover(kind: kind, samples: Array(library.videos.prefix(1)), count: library.videos.count)
            }
        case .shuffle:
            Button {
                session = ReviewSession(photos: library.photos.shuffled(), title: String(localized: "moments.mix"))
            } label: {
                CollectionCover(kind: kind, samples: [], count: library.photos.count)
            }
        case .unfiled, .screenshots:
            let assets = kind == .unfiled ? library.unfiled : library.screenshots
            let title = kind == .unfiled ? String(localized: "sort.unfiled") : String(localized: "sort.screenshots")
            Button { session = ReviewSession(photos: assets, title: title) } label: {
                CollectionCover(kind: kind, samples: [], count: assets.count)
            }
            .contextMenu {
                Button("moments.grid", systemImage: "square.grid.2x2") {
                    grid = ReviewBatch(assets: assets, title: title)
                }
            }
        }
    }

    private func sectionHeader(for moments: [PendingMoment]) -> some View {
        HStack(spacing: 6) {
            Text("moments.picks")
                .font(.system(.title, design: .rounded, weight: .bold))
                .tracking(-0.9)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if moments.isEmpty {
                history(library?.laterCount ?? 0)
                Button { settings = true } label: {
                    Image(systemName: "gearshape").frame(width: 44, height: 44)
                }
                .accessibilityLabel("tab.settings")
            } else {
                Button { dates = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar").font(.title3.weight(.medium))
                        if let month {
                            Text(month.formatted(.dateTime.year().month())).font(.subheadline.weight(.semibold))
                        }
                    }
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("moments.dates")
                .accessibilityValue(month?.formatted(.dateTime.year().month()) ?? String(localized: "moments.all"))
                .sheet(isPresented: $dates) {
                    MonthPicker(moments: moments, selection: $month)
                        .presentationDetents([.medium, .large])
                }
                Button { selecting = true } label: {
                    Text("common.select").font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
                .accessibilityLabel("moments.select")
            }
        }
        .padding(.horizontal, 20)
    }
}

struct LimitedLibraryButton: View {
    @Environment(PhotoLibraryService.self) private var library
    var body: some View {
        Button {
            guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })?.keyWindow,
                  let controller = window.rootViewController else { return }
            PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: controller) { _ in
                Task { @MainActor in library.refresh() }
            }
        } label: {
            Label("sort.moreAccess", systemImage: "photo.badge.plus")
        }
    }
}
