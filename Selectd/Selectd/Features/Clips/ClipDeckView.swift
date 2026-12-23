import Photos
import SwiftUI

struct ClipDeckView: View {
    let assets: [PHAsset]
    var prior: DeckUndo?
    var backToPhotos: (() -> Void)?
    var exit: (() -> Void)?

    @Environment(DecisionManager.self) private var decisions
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @AppStorage("haptic_enabled") private var hapticEnabled = true
    @State private var index = 0
    @State private var reviewed = IndexSet()
    @State private var history = [Int]()
    @State private var taps = TapHistory()
    @State private var playback = ClipPlayback()
    @State private var fullFrame = false
    @State private var offset: CGFloat = 0
    @State private var slide: CGFloat = 0
    @State private var movement: Movement?
    @GestureState private var isDragging = false

    private enum Movement: Equatable {
        case decide(PhotoDecision)
        case undo
    }

    private var current: PHAsset? {
        assets.indices.contains(index) ? assets[index] : nil
    }

    private var next: Int? { taps.next(after: index, reviewed: reviewed, count: assets.count) }

    private var canUndo: Bool {
        guard let last = history.last else { return reviewed.isEmpty && prior != nil }
        return assets.indices.contains(last) && decisions.decisionHistory.last?.assetID == assets[last].localIdentifier
    }

    private var previous: PhotoItem? {
        guard canUndo else { return nil }
        guard let last = history.last else { return prior?.photo }
        let item = assets[last]
        return PhotoItem(asset: item, decision: decisions.getDecision(for: item.localIdentifier))
    }

    private func browse(forward: Bool) {
        guard movement == nil else { return }
        let target: Int
        if forward {
            guard let current, decisions.keepOnTap(current.localIdentifier) else { return }
            reviewed.insert(index)
            target = taps.advance(from: index, reviewed: reviewed, count: assets.count, tapped: true)
        } else if let priorIndex = taps.back(from: index, reviewed: reviewed, count: assets.count) {
            target = priorIndex
        } else {
            if reviewed.isEmpty { backToPhotos?() }
            return
        }
        playback.stop()
        playback = ClipPlayback(isMuted: playback.isMuted)
        index = target
    }

    var body: some View {
        GeometryReader { screen in
            let insets = screen.safeAreaInsets
            let height = screen.size.height + insets.top + insets.bottom
            ZStack {
                if let current {
                    pages(current, width: screen.size.width, height: height)
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: .black.opacity(0.46), location: 0),
                                .init(color: .clear, location: 0.26),
                                .init(color: .clear, location: 0.72),
                                .init(color: .black.opacity(0.44), location: 1)
                            ], startPoint: .top, endPoint: .bottom)
                            .allowsHitTesting(false)
                        }
                        .ignoresSafeArea()
                    chrome(current, height: height)
                        .padding(.top, 6)
                        .padding(.bottom, 4)
                        .frame(width: screen.size.width, height: screen.size.height)
                } else {
                    completion(height: height)
                }
            }
            .frame(width: screen.size.width, height: screen.size.height)
            .allowsHitTesting(movement == nil)
        }
        .background(Color.canvas.ignoresSafeArea())
        .environment(\.colorScheme, current == nil ? colorScheme : .dark)
        .statusBarHidden(current != nil)
        .sensoryFeedback(.selection, trigger: index) { _, _ in hapticEnabled }
    }

    private func fills(_ asset: PHAsset) -> Bool {
        !fullFrame && asset.pixelHeight > asset.pixelWidth
    }

    private func pages(_ asset: PHAsset, width: CGFloat, height: CGFloat) -> some View {
        let size = CGSize(width: width, height: height)
        let translation = CGSize(width: slide, height: offset)
        return ZStack {
            if !reduceMotion {
                if let next {
                    let upcoming = assets[next]
                    ClipPoster(asset: upcoming, fill: fills(upcoming))
                        .modifier(PageMotion(depth: 1, size: size, offset: translation))
                } else if offset < 0 {
                    Color.canvas.offset(y: height + offset)
                }
                if let previous {
                    ClipPoster(asset: previous.asset, fill: fills(previous.asset))
                        .modifier(PageMotion(depth: -1, size: size, offset: translation))
                }
            }
            ClipStage(asset: asset, playback: playback, fill: fills(asset))
                .id(index)
                .background {
                    if !fills(asset) { ClipBackdrop(asset: asset) }
                }
                .modifier(PageMotion(depth: 0, size: size, offset: translation))
                .opacity(reduceMotion && movement != nil ? 0.35 : 1)
                .accessibilityAdjustableAction { direction in browse(forward: direction == .increment) }
                .accessibilityAction(named: Text("later", tableName: "Clips")) {
                    move(.decide(.later), height: height)
                }
        }
        .background(.black)
        .clipped()
        .contentShape(Rectangle())
        .overlay {
            HStack(spacing: 0) {
                tapZone(forward: false, width: width / 3)
                Spacer(minLength: 0)
                tapZone(forward: true, width: width / 3)
            }
        }
        .simultaneousGesture(swipe(height: height, width: width))
        .onChange(of: isDragging) { _, active in
            if !active, movement == nil { returnToPage() }
        }
    }

    private func tapZone(forward: Bool, width: CGFloat) -> some View {
        Color.clear
            .frame(width: width)
            .contentShape(Rectangle())
            .onTapGesture { browse(forward: forward) }
            .accessibilityHidden(true)
    }

    private func chrome(_ asset: PHAsset, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ClipSoundButton(playback: playback)
                Spacer()
                Button { close() } label: {
                    Image(systemName: "xmark").font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44).contentShape(Circle())
                }
                .accessibilityLabel(Text("close", tableName: "Clips"))
            }
            .padding(.horizontal, 12)
            Spacer()
            HStack {
                Spacer()
                VStack(spacing: 18) {
                    if asset.pixelHeight > asset.pixelWidth {
                        Button { fullFrame.toggle() } label: {
                            Image(systemName: fullFrame ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                                .font(.title3.weight(.semibold))
                                .frame(width: 52, height: 48).contentShape(Circle())
                        }
                        .accessibilityLabel(Text(fullFrame ? "fill" : "fit", tableName: "Clips"))
                    }
                    action(.kept, symbol: "checkmark.circle", label: "keep", height: height)
                    action(.trashed, symbol: "trash", label: "trash", height: height)
                }
            }
            .padding(.trailing, 12)
            .padding(.bottom, 18)
            .overlay(alignment: .bottom) {
                if let previous {
                    let batchSize = history.isEmpty ? prior?.count : nil
                    UndoHandle(photo: previous, batchSize: batchSize) {
                        move(.undo, height: height)
                    }
                    .highPriorityGesture(swipe(height: height))
                    .padding(.bottom, 12)
                }
            }
            ClipTimeline(playback: playback)
                .padding(.horizontal, 19)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.44), radius: 4, y: 1)
    }

    private func action(_ decision: PhotoDecision, symbol: String, label: LocalizedStringKey, height: CGFloat) -> some View {
        let pressed = movement == .decide(decision)
        return Button { move(.decide(decision), height: height) } label: {
            Image(systemName: pressed ? symbol + ".fill" : symbol)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(pressed ? (decision == .kept ? Color.mint : .red) : .white)
                .frame(width: 52, height: 52)
                .contentShape(Circle())
                .scaleEffect(pressed && !reduceMotion ? 1.2 : 1)
        }
        .accessibilityLabel(Text(label, tableName: "Clips"))
        .disabled(!playback.isReady)
    }

    private func completion(height: CGFloat) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundStyle(.tint)
            Text("finished", tableName: "Clips")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Button { close() } label: {
                Text("done", tableName: "Clips").frame(minWidth: 104)
            }
            .buttonStyle(ActionButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(LastPhotoUndo(previous: previous, back: taps.canGoBack ? { browse(forward: false) } : nil) {
            move(.undo, height: height)
        })
    }

    private func swipe(height: CGFloat, width: CGFloat = 0) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($isDragging) { _, state, _ in state = true }
            .onChanged { value in
                guard movement == nil else { return }
                let delta = value.translation
                let direction = PhotoSwipe.direction(delta, ready: width > 0 && playback.isReady, canUndo: canUndo)
                let translation = direction?.displacement(delta) ?? .zero
                slide = translation.width
                offset = max(-height, min(height, translation.height))
            }
            .onEnded { value in
                let delta = value.translation
                if abs(delta.width) > abs(delta.height) {
                    guard width > 0,
                          let direction = PhotoSwipe.release(delta, projected: value.predictedEndTranslation,
                                                             threshold: SwipeAction.threshold(for: width),
                                                             ready: playback.isReady, canUndo: canUndo),
                          case .decide(let action) = direction else { returnToPage(); return }
                    let size = CGSize(width: width, height: height)
                    let end = direction.destination(size, from: direction.displacement(delta))
                    move(.decide(action.decision), height: height, slideTo: end)
                    return
                }
                let distance = delta.height
                let projection = value.predictedEndTranslation.height
                guard abs(distance) > max(32, abs(delta.width) * 1.2),
                      distance * projection >= 0,
                      abs(distance) > min(110, height * 0.16) || abs(projection) > 160
                else { returnToPage(); return }
                move(distance < 0 ? .decide(.later) : .undo, height: height)
            }
    }

    private func returnToPage() {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            slide = 0
            offset = 0
        }
    }

    private func move(_ action: Movement, height: CGFloat, slideTo: CGSize = .zero) {
        guard movement == nil else { return }
        guard action == .undo ? canUndo : current != nil else { returnToPage(); return }
        let outgoing = current
        playback.pauseForTransition()
        movement = action
        withAnimation(reduceMotion ? .linear(duration: 0.1) : .snappy(duration: 0.26, extraBounce: 0)) {
            slide = slideTo.width
            offset = slideTo == .zero ? (action == .undo ? height : -height) : slideTo.height
        } completion: {
            switch action {
            case .decide(let value):
                if let outgoing {
                    decisions.recordDecision(for: outgoing.localIdentifier, decision: value)
                    history.append(index)
                    if history.count > decisions.maxUndoCount { history.removeFirst() }
                    reviewed.insert(index)
                    index = taps.advance(from: index, reviewed: reviewed, count: assets.count, tapped: false)
                }
            case .undo:
                if history.isEmpty, let prior {
                    prior.action {
                        offset = 0
                        movement = nil
                        if let current { playback.setActive(true, asset: current) }
                    }
                    return
                }
                if canUndo, decisions.undoLastDecision() != nil, let last = history.popLast() {
                    if decisions.getDecision(for: assets[last].localIdentifier) != .kept { reviewed.remove(last) }
                    taps.jump()
                    index = last
                }
            }
            offset = 0
            slide = 0
            playback = ClipPlayback(isMuted: playback.isMuted)
            movement = nil
        }
    }

    private func close() {
        playback.pauseForTransition()
        if let exit { exit() } else { dismiss() }
    }
}
