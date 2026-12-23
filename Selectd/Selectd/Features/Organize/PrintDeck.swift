import Photos
import SwiftUI

struct DeckUndo {
    let photo: PhotoItem
    let count: Int?
    let action: (@escaping () -> Void) -> Void
}

struct PrintDeck<Header: View>: View {
    let model: HomeViewModel
    let file: (PhotoItem) -> Void
    let close: () -> Void
    var canPreview = true
    var overview: DeckOverview?
    var nextVideo: PHAsset?
    let actions: Header
    @State private var similarities: [SimilarPhotoGroup] = []
    @State private var scanner = SimilarPhotoScanner()
    @State private var selection: ReviewBatch?
    @State private var showingStories = true
    @State private var grid: ReviewBatch?
    @State private var preparingGrid = false
    @State private var pinching = false
    @State private var browsing = false
    @State private var gridInFront = false
    @State private var expandingTile = false
    @State private var fold: CGFloat = 0

    @State private var ready = Set<String>()
    @State private var departure: (action: PhotoSwipe, from: CGSize)?
    @State private var inspecting = false
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.26)))
    private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("haptic_enabled") private var hapticEnabled = true
    @AppStorage("did_preview_photo_pinch") private var sawPinch = false
    @State private var previewTiles: [String: Bool]?
    @State private var holdingPreview = false
    @State private var peek = CGSize.zero

    var body: some View {
        GeometryReader { box in
            if let current = model.current {
                let insets = box.safeAreaInsets
                let centerY = (box.size.height + insets.bottom - insets.top) / 2 - BulkDeleteSheet.barHeight
                ZStack(alignment: .top) {
                    stage(current, insets: insets)
                        .overlay(alignment: .bottom) {
                            if !inspecting,
                               let group = similarities.first(where: { $0.ids.contains(current.id) }) {
                                let remaining = model.remaining
                                let assets = group.ids.compactMap { id in remaining.first { $0.id == id }?.asset }
                                if assets.count > 1 {
                                    ShotStrip(assets: assets, current: current.id, choose: model.show)
                                        .padding(.bottom, max(insets.bottom, 16) + (model.recentAlbumIDs.isEmpty ? 66 : 116))
                                        .opacity(fold == 0 && drag == .zero && peek == .zero && departure == nil ? 1 : 0)
                                        .allowsHitTesting(grid == nil && !pinching)
                                }
                            }
                        }
                        .opacity(reduceMotion ? 1 - fold : (gridInFront ? 0 : 1))
                        .ignoresSafeArea()
                        .zIndex(gridInFront ? 0 : 1)
                        .allowsHitTesting(!browsing && departure == nil && !model.isBusy)
                        .accessibilityHidden(browsing)
                    if let grid, let overview {
                        BulkDeleteSheet(batch: grid, selected: false, centerY: centerY, reveal: fold,
                                        previewReady: canPreview && browsing && gridInFront && !model.isBusy,
                                        thumbnailState: thumbnailState, resume: resume) { ids in
                            resume(nil)
                            overview.trash(ids, grid)
                        }
                        .id(grid.id)
                        .allowsHitTesting(browsing)
                        .accessibilityHidden(!browsing)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .background((grid == nil ? Color.black : Color.canvas).ignoresSafeArea())
                .statusBarHidden(!browsing)
                .gesture(PhotoPinch(direction: .inward(startingAt: fold),
                                    enabled: overview != nil && !inspecting && !browsing && departure == nil
                                        && !model.isBusy && selection == nil,
                                    contact: pinchContact) { _, progress in
                    preparingGrid = false
                    pinching = true
                    holdingPreview = false
                    previewTiles = nil
                    if progress > 0 { prepareGrid() }
                    if grid != nil { fold = progress }
                } end: { commit in
                    pinching = false
                    if commit && grid != nil { openGrid() } else { resume(nil) }
                })
                .overlay {
                    if model.isBusy { ProgressView().padding().glassEffect(in: Circle()) }
                }
                .task(id: model.remaining.map(\.id)) {
                    similarities = []
                    let candidates = model.remaining.map(\.asset).filter { !$0.mediaSubtypes.contains(.photoScreenshot) }
                    guard candidates.count > 1 else { return }
                    do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
                    let matches = await scanner.scan(candidates.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) })
                    if !Task.isCancelled { similarities = matches }
                }
                .sheet(item: $selection) { batch in
                    BulkDeleteSheet(batch: batch, selected: false) { ids in
                        selection = nil
                        model.trashSelection(ids)
                    }
                    .presentationDetents(batch.assets.count <= 6 ? [.medium, .large] : [.large])
                }
                .onChange(of: current.id) { collapseStories() }
                .onChange(of: model.session?.id, initial: true) {
                    model.prepareStories()
                    selection = nil
                    if browsing || pinching || holdingPreview || preparingGrid {
                        preparingGrid = false
                        holdingPreview = false
                        pinching = false
                        resume(nil)
                    }
                }
            }
        }
    }

    private func prepareGrid(preview: Bool = false) {
        guard grid == nil, let batch = overview?.photos(), !batch.assets.isEmpty else { return }
        if preview {
            guard batch.assets.count > 1, batch.assets.first?.localIdentifier == model.current?.id else { return }
            previewTiles = [:]
        }
        grid = batch
    }

    private func thumbnailState(_ id: String, ready: Bool) {
        previewTiles?[id] = ready
    }

    private var storiesVisible: Bool { showingStories && model.hasOtherStories }

    private var pinchCue: (() async -> Void)? {
        guard overview != nil, !storiesVisible, !sawPinch || previewTiles != nil else { return nil }
        return { await previewPinch() }
    }

    private func pinchContact(_ fingers: Int) {
        if fingers > 0, previewTiles != nil, fold > 0 {
            holdingPreview = true
            previewTiles = nil
        } else if fingers == 2, grid == nil, !browsing, !pinching {
            prepareGrid()
            preparingGrid = grid != nil
        } else if fingers == 0, preparingGrid {
            preparingGrid = false
            grid = nil
        } else if fingers == 0, holdingPreview {
            holdingPreview = false
            resume(nil)
        }
    }

    private func previewPinch() async {
        guard !sawPinch, !storiesVisible, !pinching, !browsing, grid == nil, !Task.isCancelled else { return }
        prepareGrid(preview: true)
        guard previewTiles != nil else { return }
        defer {
            if previewTiles != nil {
                previewTiles = nil
                grid = nil
                fold = 0
            }
        }
        do {
            for _ in 0..<10 {
                try await Task.sleep(for: .milliseconds(90))
                guard let previewTiles, !sawPinch else { return }
                if previewTiles.count < 2 || previewTiles.values.contains(false) { continue }
                sawPinch = true
                let start = CACurrentMediaTime()
                repeat {
                    try await Task.sleep(for: .milliseconds(8))
                    guard self.previewTiles != nil else { return }
                    fold = PhotoPinch.preview(at: CACurrentMediaTime() - start)
                } while fold > 0
                return
            }
        } catch {
            return
        }
    }

    private func openGrid() {
        prepareGrid()
        guard grid != nil else { return }
        preparingGrid = false
        previewTiles = nil
        holdingPreview = false
        sawPinch = true
        showingStories = false
        browsing = true
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
            fold = 1
        } completion: {
            if browsing { gridInFront = true }
        }
    }

    private func resume(_ id: String?) {
        expandingTile = id != nil
        if let id, let grid { overview?.focus(id, grid) }
        browsing = false
        gridInFront = false
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
            fold = 0
        } completion: {
            if !browsing && !pinching {
                grid = nil
                expandingTile = false
            }
        }
    }

    private func stage(_ current: PhotoItem, insets: EdgeInsets) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let previous = model.previous
            let threshold = SwipeAction.threshold(for: size.width)
            let intent = pinching || browsing ? .zero : (drag == .zero ? peek : drag)
            let active = PhotoSwipe.direction(intent, ready: ready.contains(current.id), canUndo: previous != nil)
            let distance = max(abs(drag.width), abs(drag.height))
            let progress = min(1, distance / threshold)
            let offset = motion(in: size)
            let staged = model.stagedPhotos
            let photos = (previous.map { [$0] } ?? []) + staged
            let next = model.nextPhoto
            let folding = grid != nil && !preparingGrid && (previewTiles == nil || fold > 0)
            ZStack {
                if !browsing, !pinching, !inspecting {
                    photoTap(current, width: size.width)
                }
                if next == nil, let nextVideo {
                    ClipPoster(asset: nextVideo, fill: nextVideo.pixelHeight > nextVideo.pixelWidth, pixels: 320)
                        .modifier(PageMotion(depth: 1, size: size, offset: offset))
                        .opacity(folding ? 0 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                ForEach(photos.enumerated(), id: \.element.id) { index, item in
                    let depth = index - (previous == nil ? 0 : 1)
                    let front = depth == 0
                    let hidden = front ? (reduceMotion && departure != nil) : (folding || (depth > 0 && item.id != next?.id))
                    card(item, front: front, width: size.width)
                        .modifier(PageMotion(depth: depth, size: size, offset: offset))
                        .opacity(hidden ? 0 : 1)
                        .zIndex(front ? 1 : 0)
                        .allowsHitTesting(front)
                        .accessibilityHidden(!front || browsing)
                        .transition(.identity)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .overlay {
                if departure == nil, intent.height != 0, intent.width == 0, let active {
                    verticalFeedback(active, progress: min(1, abs(intent.height) / threshold), insets: insets)
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(swipe(current, threshold: threshold),
                                 isEnabled: !inspecting && !browsing && !pinching && selection == nil)
            .overlay {
                if !browsing {
                    let collapse = reduceMotion ? 0 : min(1, distance / (threshold * 1.45))
                    controls(current, previous: previous, insets: insets,
                             expansion: storiesVisible ? 1 - collapse : 0,
                             progress: departure == nil ? progress : 1)
                        .disabled(grid != nil && previewTiles == nil)
                        .allowsHitTesting(drag == .zero && !pinching)
                        .opacity(max(0, 1 - fold * 6))
                }
            }
            .modifier(FirstSwipePreview(photoID: current.id, index: model.currentCardIndex,
                                        available: canPreview && selection == nil && !inspecting && !model.isBusy
                                            && departure == nil && !pinching && (grid == nil || previewTiles != nil)
                                            && ready.contains(current.id),
                                        nextReady: next.map { ready.contains($0.id) } == true,
                                        previousReady: previous.map { ready.contains($0.id) } == true,
                                        size: size, offset: $peek,
                                        previewPinch: pinchCue))
            .sensoryFeedback(.impact(weight: .light), trigger: progress >= 1 ? active : nil) { _, action in
                action != nil && hapticEnabled
            }
        }
    }

    private func motion(in size: CGSize) -> CGSize {
        if pinching || browsing { return .zero }
        if reduceMotion { return drag }
        if let departure { return departure.action.destination(size, from: departure.from) }
        if drag != .zero { return drag }
        return peek
    }

    private func photoTap(_ photo: PhotoItem, width: CGFloat) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(LongPressGesture(minimumDuration: 0.36, maximumDistance: 10)
                .exclusively(before: SpatialTapGesture())
                .onEnded { event in
                    guard !model.isBusy, departure == nil, !inspecting, !pinching, !browsing else { return }
                    switch event {
                    case .first:
                        guard ready.contains(photo.id), model.current?.id == photo.id else { return }
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { inspecting = true }
                    case .second(let tap):
                        model.tap(tap.location.x < width / 3 ? .previous : .keepAndAdvance)
                    }
                })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(photo.asset.displayDate)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { inspecting.toggle() }
            .accessibilityAdjustableAction { direction in
                model.tap(direction == .increment ? .keepAndAdvance : .previous)
            }
            .accessibilityActions {
                if overview != nil { Button("moments.grid", action: openGrid) }
                ForEach(SwipeAction.allCases, id: \.self) { action in
                    Button { perform(.decide(action), for: photo) } label: { action.title }
                }
            }
    }

    @ViewBuilder
    private func photoMenu(_ photo: PhotoItem) -> some View {
        if overview != nil {
            Button("moments.grid", systemImage: "square.grid.3x3") {
                inspecting = false
                openGrid()
            }
        }
        ForEach([SwipeAction.keep, .later, .trash], id: \.self) { action in
            Button(role: action == .trash ? .destructive : nil) {
                inspecting = false
                perform(.decide(action), for: photo)
            } label: {
                Label { action.title } icon: { Image(systemName: action.symbol) }
            }
        }
    }

    private func card(_ photo: PhotoItem, front: Bool, width: CGFloat) -> some View {
        let asset = photo.asset
        let fit = asset.pixelWidth >= asset.pixelHeight || asset.mediaSubtypes.contains(.photoScreenshot)
        let side = PhotoGridLayout.side(for: width)
        return PhotoCardView(photoItem: photo, fit: fit, fold: front && !reduceMotion ? fold : 0,
                             tileSide: expandingTile ? side * PhotoGridLayout.expandedScale : side) { loaded in
            if loaded { ready.insert(photo.id) } else { ready.remove(photo.id) }
        }
    }

    private func verticalFeedback(_ action: PhotoSwipe, progress: CGFloat, insets: EdgeInsets) -> some View {
        let undo = action == .undo
        return Image(systemName: undo ? "arrow.uturn.backward" : SwipeAction.later.symbol)
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 54, height: 38)
            .background(progress >= 1 ? Color.accentColor : .black.opacity(0.56), in: .capsule)
            .scaleEffect(reduceMotion ? 1 : 0.8 + progress * 0.2)
            .frame(maxHeight: .infinity, alignment: undo ? .top : .bottom)
            .padding(.vertical, undo ? insets.top + 68 : max(20, insets.bottom))
            .opacity(min(1, progress * 2))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func collapseStories() {
        guard showingStories else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.31)) { showingStories = false }
    }

    private func controls(_ photo: PhotoItem, previous: PhotoItem?, insets: EdgeInsets,
                          expansion: CGFloat, progress: CGFloat) -> some View {
        let multiple = model.hasOtherStories
        return VStack(spacing: 6) {
            if !inspecting { progressTrack }
            HStack(spacing: 2) {
                if inspecting {
                    PhotoDetails(asset: photo.asset)
                } else if multiple {
                    Button {
                        if showingStories {
                            collapseStories()
                        } else {
                            model.prepareStories()
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.34)) { showingStories = true }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            title
                            Image(systemName: "chevron.down")
                                .font(.caption.bold())
                                .rotationEffect(.degrees(180 * expansion))
                        }
                        .padding(.leading, 40 * (1 - expansion))
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("moments.showAll")
                    .accessibilityValue(model.title)
                } else {
                    title.frame(minHeight: 44)
                }
                Spacer(minLength: 4)
                if !inspecting {
                    Button {
                        showingStories = false
                        selection = ReviewBatch(assets: model.remaining.map(\.asset), title: model.title)
                    } label: {
                        Text("common.select")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    actions
                }
                Button {
                    if inspecting { inspecting = false }
                    else {
                        showingStories = false
                        close()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text("close", tableName: "Swipe"))
            }
            .font(.title3.weight(.semibold))
            .padding(.leading, 18)
            .padding(.trailing, 10)
            .overlay {
                if multiple, !inspecting {
                    StoryPicker(model: model, expanded: showingStories, expansion: expansion) { story in
                        model.showStory(story)
                        collapseStories()
                    }
                    .accessibilityHidden(!showingStories)
                }
            }
            .zIndex(1)
            if inspecting {
                ZoomablePhoto(asset: photo.asset)
                    .id(photo.id)
                    .onTapGesture { inspecting = false }
                    .contextMenu { photoMenu(photo) }
                    .padding(.horizontal, 10)
                if model.remaining.count > 1 {
                    PhotoStrip(model: model, current: photo)
                }
            } else {
                Spacer(minLength: 0)
            }
            RecentAlbums(model: model, photo: photo)
                .disabled(!ready.contains(photo.id))
                .padding(.horizontal, 16)
                .opacity(1 - progress)
            HStack {
                Button { model.handleFavorite() } label: {
                    Image(systemName: photo.asset.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(photo.asset.isFavorite ? Color.pink : Color.white)
                        .frame(width: 48, height: 48).contentShape(Circle())
                }
                .accessibilityLabel("home.action.favorite")
                .accessibilityHint(Text("favoriteHint", tableName: "Swipe"))
                .disabled(!ready.contains(photo.id))
                Spacer(minLength: 0)
                if let previous {
                    UndoHandle(photo: previous, batchSize: model.undoCount) { perform(.undo, for: photo) }
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                Spacer(minLength: 0)
                Button { file(photo) } label: {
                    Image(systemName: "folder.badge.plus").frame(width: 48, height: 48).contentShape(Circle())
                }
                .accessibilityLabel("library.add")
                .disabled(!ready.contains(photo.id))
            }
            .font(.title3.weight(.medium))
            .padding(.horizontal, 12)
            .frame(height: 56)
            .opacity(1 - progress)
            .animation(reduceMotion ? nil : .snappy(duration: 0.27), value: previous == nil)
        }
        .padding(.top, max(insets.top, 12) + 4)
        .padding(.bottom, max(insets.bottom, 16))
        .padding(.leading, insets.leading)
        .padding(.trailing, insets.trailing)
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.44), radius: 4, y: 1)
        .background {
            if inspecting { Color.black }
            LinearGradient(stops: [
                .init(color: .black.opacity(0.58), location: 0),
                .init(color: .black.opacity(0.28 + 0.23 * expansion), location: 0.12 + expansion * 0.12),
                .init(color: .clear, location: 0.24 + expansion * 0.14),
                .init(color: .clear, location: inspecting ? 0.45 : 0.69),
                .init(color: .black.opacity(0.54 * (1 - progress)), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
        }
    }

    private var title: some View {
        Text(model.title)
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .contentTransition(.interpolate)
    }

    @ViewBuilder
    private var progressTrack: some View {
        if model.count > 1 {
            HStack(spacing: 4) {
                ForEach(0..<model.count, id: \.self) { index in
                    Capsule().fill(.white.opacity(index <= model.position ? 1 : 0.36)).frame(height: 2.5)
                }
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(model.position + 1) / \(model.count)"))
        }
    }

    private var canUndo: Bool { model.canUndo }

    private func swipe(_ photo: PhotoItem, threshold: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($drag) { value, state, _ in
                let intent = PhotoSwipe.direction(value.translation, ready: ready.contains(photo.id), canUndo: canUndo)
                state = intent?.displacement(value.translation) ?? .zero
            }
            .onChanged { _ in
                if holdingPreview { pinchContact(0) }
            }
            .onEnded { value in
                guard let action = PhotoSwipe.release(value.translation, projected: value.predictedEndTranslation,
                                                      threshold: threshold, ready: ready.contains(photo.id),
                                                      canUndo: canUndo) else { return }
                perform(action, for: photo, from: action.displacement(value.translation))
            }
    }

    private func perform(_ action: PhotoSwipe, for photo: PhotoItem, from drag: CGSize = .zero) {
        guard !pinching, !preparingGrid, !browsing, departure == nil, !model.isBusy, model.current?.id == photo.id else { return }
        switch action {
        case .undo:
            guard canUndo else { return }
        case .decide(.later):
            break
        case .decide:
            guard ready.contains(photo.id) else { return }
        }
        collapseStories()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) {
            departure = (action, drag)
        } completion: {
            switch action {
            case .decide(let decision):
                model.decide(decision, for: photo.id)
                departure = nil
            case .undo:
                guard model.current?.id == photo.id else {
                    departure = nil
                    return
                }
                model.undo { departure = nil }
            }
        }
    }
}
