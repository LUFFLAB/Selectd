import SwiftUI

/// 사진 한 장, 또는 한 장면의 모든 컷
struct PageView: View {
    let page: FeedModel.Page
    let model: FeedModel
    let size: CGSize
    /// 지금 보는 영상만 재생한다. 앞뒤 장면은 멈춘 그림만 보여 준다.
    var live = false
    var held = false
    var muted = Binding.constant(true)

    var body: some View {
        if let shot = page.single {
            let rect = shot.rect(in: size)
            Group {
                if shot.kind == .video, live {
                    ClipStage(shot: shot, stage: size, held: held, muted: muted)
                } else {
                    ShotImage(id: shot.id, size: .full)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item"))
            .accessibilityAddTraits(.isImage)
        } else {
            let layout = SheetLayout(count: page.shots.count, aspect: SheetLayout.aspect(of: page.shots), in: size)
            ZStack {
                ForEach(Array(page.shots.enumerated()), id: \.element.id) { index, shot in
                    let frame = layout.frames[index]
                    SheetFrame(shot: shot, size: frame.width > 150 ? .full : .cell,
                               circled: model.isCircled(shot.id, in: page),
                               cut: model.cuts.contains(shot.id))
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.6).combined(with: .opacity),
                            removal: .scale(scale: 0.08).combined(with: .offset(x: 40 - frame.midX, y: size.height + 30 - frame.midY))
                        ))
                        .accessibilityAction { model.toggleCircle(shot.id) }
                }
            }
            .animation(.snappy(duration: 0.34), value: page.shots)
        }
    }
}

struct SheetFrame: View {
    let shot: Shot
    let size: PhotoLibraryService.ImageSize
    let circled: Bool
    let cut: Bool

    var body: some View {
        ShotImage(id: shot.id, size: size)
            .opacity(cut ? 0.38 : 1)
            .overlay {
                GreaseMark(kind: .circle, progress: circled ? 1 : 0, seed: shot.id.greaseSeed)
                    .opacity(circled ? 1 : 0)
                    .animation(circled ? .easeOut(duration: 0.3) : .easeIn(duration: 0.1), value: circled)
            }
            .overlay {
                GreaseMark(kind: .cross, progress: cut ? 1 : 0)
                    .opacity(cut ? 1 : 0)
                    .animation(cut ? .easeOut(duration: 0.18) : .easeIn(duration: 0.1), value: cut)
            }
            .accessibilityElement()
            .accessibilityLabel(shot.date?.formatted(date: .abbreviated, time: .standard) ?? String(localized: "photo.item"))
            .accessibilityAddTraits(circled ? [.isImage, .isSelected] : .isImage)
    }
}

/// 손에서 놓인 사진. 다음 사진을 기다리게 하지 않고 혼자 날아간다.
struct Flight: Identifiable {
    let id = UUID()
    let shot: Shot
    let rect: CGRect
    let from: CGSize
    let verdict: PhotoDecision
}

struct FlightView: View {
    let flight: Flight
    let stage: CGSize
    let done: () -> Void
    @State private var away = false

    var body: some View {
        let trash = CGSize(width: 40 - stage.width / 2, height: stage.height / 2 + 30)
        let end = flight.verdict == .trashed ? trash
            : CGSize(width: stage.width * 1.15, height: flight.from.height)
        ShotImage(id: flight.shot.id, size: flight.rect.width > 150 ? .full : .cell)
            .overlay {
                GreaseMark(kind: flight.verdict == .trashed ? .cross : .circle, seed: flight.shot.id.greaseSeed)
            }
            .frame(width: flight.rect.width, height: flight.rect.height)
            .scaleEffect(away && flight.verdict == .trashed ? 0.06 : 1)
            .opacity(away && flight.verdict == .trashed ? 0.4 : 1)
            .position(x: flight.rect.midX, y: flight.rect.midY)
            .offset(away ? end : flight.from)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeIn(duration: flight.verdict == .trashed ? 0.3 : 0.22)) { away = true } completion: { done() }
            }
    }
}

struct FeedStage: View {
    let model: FeedModel
    let active: Bool
    @Binding var armed: Bool
    @Binding var thrown: [Shot]
    /// 사진을 버린 직후에는 휴지통 버튼이 다음 사진을 받지 않는다.
    @Binding var quietUntil: Date
    let onPinch: () -> Void
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Touch: Equatable {
        case idle, pending, horizontal, vertical, sweep, look, ignored
    }

    @State private var touch = Touch.idle
    @State private var drag = CGSize.zero
    @State private var slide: CGFloat = 0
    @State private var flights: [Flight] = []
    @State private var sparks: [(id: UUID, point: CGPoint)] = []
    @State private var sweep: CutSweep?
    /// 손을 댔을 때 보던 장면. 그사이 장면이나 든 컷이 바뀌면 그 손짓은 버린다.
    @State private var began: FeedModel.Page?
    @State private var look: (point: CGPoint, index: Int)?
    @State private var hold: Task<Void, Never>?
    @State private var pinch: CGFloat = 1
    @State private var pinching = false
    @State private var zoomAnchor = UnitPoint.center
    @State private var held = false
    @State private var muted = true
    @GestureState private var touching = false
    @GestureState private var magnifying = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let height = size.height + 24
            let below = below(size)
            ZStack {
                if touch == .horizontal, let next = model.upcoming {
                    let progress = SwipeMotion.progress(drag, .horizontal, in: size)
                    PageView(page: next, model: model, size: size)
                        .scaleEffect(0.94 + 0.06 * progress)
                        .opacity(0.25 + 0.6 * progress)
                        .id("under-\(next.id)")
                }
                if let before = model.preceding {
                    PageView(page: before, model: model, size: size)
                        .offset(y: verticalOffset - height)
                        .id("before-\(before.id)")
                }
                current(size)
                    .offset(x: touch == .horizontal ? drag.width : 0, y: verticalOffset)
                    .scaleEffect(pinch, anchor: zoomAnchor)
                if let next = model.upcoming {
                    PageView(page: next, model: model, size: size)
                        .opacity(model.position == .end ? 0.45 + 0.55 * min(1, -verticalOffset / 160) : 1)
                        .offset(y: verticalOffset + below)
                        .id("next-\(next.id)")
                    if model.position == .end, let day = model.upcomingDay {
                        Text(dayTitle(day))
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(.leading, 18)
                            .offset(y: verticalOffset + size.height - Self.peek - 34)
                    }
                } else if model.recapFollows {
                    RecapView(model: model).offset(y: verticalOffset + height)
                }
                ForEach(flights) { flight in
                    FlightView(flight: flight, stage: size) { flights.removeAll { $0.id == flight.id } }
                }
                ForEach(sparks, id: \.id) { spark in
                    KeepSpark(point: spark.point, seed: Int(spark.point.x)) { sparks.removeAll { $0.id == spark.id } }
                }
                if let look, let page = model.page, page.single == nil, page.shots.indices.contains(look.index) {
                    LookView(page: page, index: look.index, model: model, size: size)
                        .transition(.opacity.animation(.easeOut(duration: 0.1)))
                }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(stroke(in: size))
            .simultaneousGesture(magnify)
            .onChange(of: touching) { _, on in
                // 전화나 알림이 손짓을 가로채면 onEnded가 오지 않는다.
                if !on { Task { if !touching, touch != .idle { cancel() } } }
            }
            .onChange(of: magnifying) { _, on in
                if !on { Task { if !magnifying, pinching { endPinch() } } }
            }
            .onChange(of: model.position) { _, _ in drag = .zero }
            .onChange(of: thrown) { _, shots in
                guard !shots.isEmpty, let page = model.page else { return }
                thrown = []
                let frames = page.single.map { [$0.rect(in: size)] } ?? layout(page, size).frames
                model.trash(shots.map(\.id))
                // 정하지 않은 컷이 남은 장면은 제자리에서 다시 모인다.
                guard model.page?.id != page.id || model.isFinished else { return }
                flights += zip(page.shots, frames).filter { shots.contains($0.0) }.map {
                    Flight(shot: $0.0, rect: $0.1, from: .zero, verdict: .trashed)
                }
            }
        }
        .clipped()
    }

    /// 하루 끝에서 아래쪽에 미리 보이는 다음 날의 높이
    private static let peek: CGFloat = 96

    /// 다음 장면이 기다리는 자리
    private func below(_ size: CGSize) -> CGFloat {
        guard model.position == .end, let next = model.upcoming else { return size.height + 24 }
        let top = next.single?.rect(in: size).minY ?? layout(next, size).frames.first?.minY ?? 0
        return size.height - Self.peek - top
    }

    private var verticalOffset: CGFloat { slide + (touch == .vertical ? drag.height : 0) }

    @ViewBuilder
    private func current(_ size: CGSize) -> some View {
        if let page = model.page {
            PageView(page: page, model: model, size: size, live: active, held: held, muted: $muted)
                .overlay {
                    if touch == .horizontal, let shot = page.single {
                        let rect = shot.rect(in: size)
                        GreaseMark(kind: drag.width < 0 ? .cross : .circle,
                                   progress: SwipeMotion.progress(drag, .horizontal, in: size), seed: shot.id.greaseSeed)
                            .frame(width: rect.width, height: rect.height)
                    }
                }
                .id(page.id)
        } else {
            RecapView(model: model).padding(.bottom, model.upcoming == nil ? 0 : Self.peek + 40)
        }
    }

    // MARK: - 한 손가락

    private func stroke(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touching) { _, on, _ in on = true }
            .onChanged { value in changed(value, in: size) }
            .onEnded { value in ended(value, in: size) }
    }

    private func changed(_ value: DragGesture.Value, in size: CGSize) {
        guard !pinching else { return }
        if touch == .idle {
            touch = .pending
            began = model.page
            beginHold(at: value.startLocation, in: size)
        }
        if model.page != began, touch != .ignored {
            cancel()
            touch = .ignored
        }
        if touch == .pending, let axis = SwipeMotion.axis(for: value.translation, onSheet: model.page.map { $0.single == nil } ?? false) {
            hold?.cancel()
            if axis == .vertical {
                touch = .vertical
            } else if let page = model.page, page.single != nil {
                touch = .horizontal
            } else if model.page != nil {
                touch = .sweep
                beginSweep(at: value.startLocation, in: size)
            } else {
                touch = .ignored
            }
        }
        switch touch {
        case .horizontal:
            drag = value.translation
            let ready = SwipeMotion.progress(drag, .horizontal, in: size) >= 1 && drag.width < 0
            if ready != armed {
                armed = ready
                Haptic.armed.play()
            }
        case .vertical:
            // 갈 곳이 없으면 끝에서 버틴다.
            let blocked = value.translation.height > 0 && !model.hasPrevious
            drag = CGSize(width: 0, height: value.translation.height * (blocked ? 0.22 : 1))
        case .sweep: extendSweep(to: value.location, in: size)
        case .look: moveLook(to: value.location)
        default: break
        }
    }

    private func ended(_ value: DragGesture.Value, in size: CGSize) {
        hold?.cancel()
        let finished = touch
        guard !pinching, model.page == began else {
            cancel()
            return
        }
        switch finished {
        case .pending: tap(at: value.location, in: size)
        case .horizontal:
            settle(SwipeMotion.result(value.translation, predicted: value.predictedEndTranslation, axis: .horizontal, in: size), in: size)
        case .vertical:
            settle(SwipeMotion.result(value.translation, predicted: value.predictedEndTranslation, axis: .vertical, in: size), in: size)
        case .look: endLook()
        default: break
        }
        if touch == finished { touch = .idle }
        sweep = nil
        armed = false
    }

    private func cancel() {
        hold?.cancel()
        if touch == .look { endLook() }
        // 끝까지 쓸지 않은 표시는 없던 일로 한다.
        if let sweep, model.page?.id == began?.id { model.mark(sweep.initial) }
        withAnimation(.snappy(duration: 0.25)) {
            drag = .zero
            touch = .idle
        }
        sweep = nil
        armed = false
    }

    private func tap(at point: CGPoint, in size: CGSize) {
        guard let page = model.page else {
            point.x < size.width * 0.28 ? model.previous() : model.next()
            Haptic.pass.play()
            return
        }
        if page.single != nil {
            if point.x < size.width * 0.28 {
                guard model.hasPrevious else { return }
                model.previous()
            } else {
                model.pass()
                sparks.append((UUID(), point))
            }
            Haptic.pass.play()
        } else if let index = layout(page, size).index(at: point) {
            model.toggleCircle(page.shots[index].id)
            Haptic.circle.play()
        }
    }

    private func settle(_ result: SwipeMotion.Result?, in size: CGSize) {
        guard let result else {
            withAnimation(.snappy(duration: 0.28)) { drag = .zero }
            return
        }
        switch result {
        case .trash, .keep:
            // 아직 받지 못해 보이지 않는 사진은 버리지 않는다.
            guard let shot = model.page?.single, result == .keep || photos.seen.contains(shot.id) else {
                withAnimation(.snappy(duration: 0.28)) { drag = .zero }
                return
            }
            flights.append(Flight(shot: shot, rect: shot.rect(in: size), from: drag,
                                  verdict: result == .trash ? .trashed : .kept))
            touch = .idle
            drag = .zero
            if result == .trash {
                quietUntil = .now.addingTimeInterval(0.35)
                Haptic.drop.play()
                model.trash([shot.id])
            } else {
                Haptic.circle.play()
                model.pass()
            }
        case .next, .previous:
            guard result == .next || model.hasPrevious else {
                withAnimation(.snappy(duration: 0.28)) { drag = .zero }
                return
            }
            let height = size.height + 24
            let from = drag.height + (result == .next ? below(size) : -height)
            touch = .idle
            drag = .zero
            result == .next ? model.pass() : model.previous()
            Haptic.pass.play()
            guard !reduceMotion else { return }
            slide = from
            withAnimation(.snappy(duration: 0.3, extraBounce: 0)) { slide = 0 }
        }
    }

    // MARK: - 쓸어서 버릴 컷 표시하기

    private func layout(_ page: FeedModel.Page, _ size: CGSize) -> SheetLayout {
        SheetLayout(count: page.shots.count, aspect: SheetLayout.aspect(of: page.shots), in: size)
    }

    private func beginSweep(at point: CGPoint, in size: CGSize) {
        guard let page = model.page, let start = layout(page, size).nearest(to: point) else { return }
        sweep = CutSweep(start: start, initial: model.cuts)
    }

    private func extendSweep(to point: CGPoint, in size: CGSize) {
        guard let sweep, let page = model.page, let end = layout(page, size).nearest(to: point) else { return }
        let before = model.cuts
        model.mark(sweep.marks(through: end, in: page.shots.map(\.id)))
        if model.cuts != before { Haptic.cut.play() }
    }

    // MARK: - 누르고 크게 보기

    private func beginHold(at point: CGPoint, in size: CGSize) {
        hold?.cancel()
        hold = Task {
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled, touch == .pending, let page = model.page else { return }
            if let shot = page.single {
                if shot.kind == .video {
                    held = true
                } else {
                    let rect = shot.rect(in: size)
                    zoomAnchor = UnitPoint(x: min(rect.maxX, max(rect.minX, point.x)) / size.width,
                                           y: min(rect.maxY, max(rect.minY, point.y)) / size.height)
                    withAnimation(.snappy(duration: 0.24)) { pinch = 2.6 }
                }
                look = (point, 0)
            } else if let index = layout(page, size).index(at: point) {
                look = (point, index)
            } else {
                return
            }
            stageSize = size
            touch = .look
            Haptic.circle.play()
        }
    }

    @State private var stageSize = CGSize.zero

    private func moveLook(to point: CGPoint) {
        guard let current = look, let page = model.page else { return }
        if let shot = page.single {
            guard shot.kind != .video else { return }
            // 손가락을 옮기면 그쪽이 보이도록 확대한 자리를 따라 옮긴다.
            let x = zoomAnchor.x + (point.x - current.point.x) / stageSize.width * 1.6
            let y = zoomAnchor.y + (point.y - current.point.y) / stageSize.height * 1.6
            zoomAnchor = UnitPoint(x: min(1, max(0, x)), y: min(1, max(0, y)))
            look = (point, 0)
        } else {
            let step = Int(((point.x - current.point.x) / 26).rounded(.towardZero))
            guard step != 0 else { return }
            let index = min(page.shots.count - 1, max(0, current.index + step))
            look = (CGPoint(x: current.point.x + CGFloat(step) * 26, y: point.y), index)
            if index != current.index { Haptic.cut.play() }
        }
    }

    private func endLook() {
        look = nil
        held = false
        withAnimation(.snappy(duration: 0.24)) { pinch = 1 }
    }

    // MARK: - 두 손가락

    private var magnify: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.03)
            .updating($magnifying) { _, on, _ in on = true }
            .onChanged { value in
                if !pinching {
                    pinching = true
                    cancel()
                    touch = .ignored
                    zoomAnchor = value.magnification < 1 ? .center : value.startAnchor
                }
                let single = model.page?.single != nil
                pinch = min(5, max(0.5, value.magnification < 1 || single ? value.magnification : 1))
            }
            .onEnded { value in
                if value.magnification < 0.8 { onPinch() }
                endPinch()
            }
    }

    private func endPinch() {
        pinching = false
        // 먼저 뗀 손가락 뒤에 남은 손가락이 새 손짓을 시작하지 않게 한다.
        touch = touching ? .ignored : .idle
        withAnimation(.snappy(duration: 0.28)) { pinch = 1 }
    }
}

/// 손가락을 옆으로 옮기면 같은 크기와 자리에서 앞뒤 컷이 바뀐다.
private struct LookView: View {
    let page: FeedModel.Page
    let index: Int
    let model: FeedModel
    let size: CGSize

    var body: some View {
        let shot = page.shots[index]
        let rect = shot.rect(in: size)
        ZStack {
            Color.black
            ShotImage(id: shot.id, size: .full)
                .overlay {
                    if model.isCircled(shot.id, in: page) {
                        GreaseMark(kind: .circle, seed: shot.id.greaseSeed)
                    } else if model.cuts.contains(shot.id) {
                        GreaseMark(kind: .cross)
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 3) {
                ForEach(page.shots.indices, id: \.self) { item in
                    Capsule().fill(item == index ? Color.white : .white.opacity(0.3))
                        .frame(maxWidth: 14, maxHeight: 3)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
        }
        .allowsHitTesting(false)
    }
}

/// 탭해서 남긴 자리에 스치는 색연필 자국
private struct KeepSpark: View {
    let point: CGPoint
    let seed: Int
    let done: () -> Void
    @State private var drawn = false
    @State private var gone = false

    var body: some View {
        GreaseMark(kind: .circle, progress: drawn ? 1 : 0, seed: seed)
            .frame(width: 66, height: 66)
            .opacity(gone ? 0 : 1)
            .position(point)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeOut(duration: 0.2)) { drawn = true }
                withAnimation(.easeIn(duration: 0.16).delay(0.24)) { gone = true } completion: { done() }
            }
    }
}

/// 하루가 끝나면 남긴 사진이 한 판으로 모인다.
struct RecapView: View {
    let model: FeedModel

    var body: some View {
        GeometryReader { proxy in
            let shots = Array(model.kept.prefix(240))
            let area = CGSize(width: proxy.size.width - 24, height: proxy.size.height - 24)
            let layout = SheetLayout(count: shots.count, aspect: 1, in: area, gap: 2)
            ZStack {
                ForEach(Array(shots.enumerated()), id: \.element.id) { index, shot in
                    let frame = layout.frames[index]
                    ShotImage(id: shot.id, size: frame.width > 60 ? .cell : .strip, fill: true)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX + 12, y: frame.midY + 12)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement()
        .accessibilityLabel("library.kept")
    }
}
