import SwiftUI

/// 화면을 채우는 사진 한 장. 맨 위에 있는 영상만 재생한다.
private struct CardView: View {
    let shot: Shot
    let size: CGSize
    /// 앞 사진 뒤에 깔려 있으면 false
    let isShown: Bool
    let x: CGFloat
    var live = false
    var held = false
    var muted = Binding.constant(true)

    var body: some View {
        let rect = shot.rect(in: size)
        ZStack {
            if shot.kind == .video, live {
                ClipStage(shot: shot, stage: size, held: held, muted: muted).transition(.identity)
            } else {
                ShotImage(id: shot.id, size: .full, isShown: isShown)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .transition(.identity)
            }
            SwipeTint(x: x, size: size).clipShape(Path(rect))
        }
        .frame(width: size.width, height: size.height)
    }
}

/// 손에서 놓인 사진. 놓은 자리와 속도를 이어받아 혼자 날아가므로 다음 사진이 기다리지 않는다.
private struct Flight: Identifiable {
    let id = UUID()
    let shot: Shot
    let from: CGSize
    let to: CGSize
    let anchor: UnitPoint
    /// 남은 거리를 1로 본 처음 속도
    let speed: Double
    let showsEdge: Bool
    let armed: Bool
}

private struct FlightView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let flight: Flight
    let size: CGSize
    let done: () -> Void
    @State private var away = false

    var body: some View {
        let place = away && !reduceMotion ? flight.to : flight.from
        let x = flight.showsEdge ? place.width : 0
        CardView(shot: flight.shot, size: size, isShown: false, x: x)
            .rotationEffect(reduceMotion ? .zero : SwipeMotion.tilt(place.width, anchor: flight.anchor, in: size), anchor: flight.anchor)
            .offset(place)
            .overlay { SwipeSign(x: x, photo: flight.shot.rect(in: size), size: size, armed: flight.armed || away) }
            .opacity(away && reduceMotion ? 0 : 1)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(reduceMotion ? .easeInOut(duration: 0.3)
                    : .interpolatingSpring(mass: 1, stiffness: 130, damping: 22, initialVelocity: flight.speed)) { away = true }
            }
            .task {
                try? await Task.sleep(for: .milliseconds(600))
                done()
            }
    }
}

struct FeedStage: View {
    /// 되돌린 사진이 들어올 쪽
    struct Comeback: Equatable {
        let id = UUID()
        let side: CGFloat
    }

    let model: FeedModel
    let active: Bool
    let comeback: Comeback?
    let onPinch: () -> Void
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private enum Touch: Equatable { case idle, pending, card, look, ignored }

    @State private var touch = Touch.idle
    @State private var drag = CGSize.zero
    @State private var anchor = UnitPoint.top
    @State private var armed = false
    /// 손으로 밀 때만 결과를 보여 준다. 되돌아오는 사진에는 붙이지 않는다.
    @State private var showsEdge = false
    @State private var flights: [Flight] = []
    /// 손을 댔을 때 보던 사진. 그사이 사진이 바뀌면 그 손짓은 버린다.
    @State private var began: String?
    @State private var look: CGPoint?
    @State private var hold: Task<Void, Never>?
    @State private var zoom: CGFloat = 1
    @State private var pinching = false
    @State private var zoomAnchor = UnitPoint.center
    @State private var held = false
    @State private var muted = true
    @GestureState private var touching = false
    @GestureState private var magnifying = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                deck(size)
                ForEach(flights) { flight in
                    FlightView(flight: flight, size: size) { flights.removeAll { $0.id == flight.id } }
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
            .onChange(of: comeback) { _, comeback in
                if let comeback { enter(from: comeback.side, in: size) }
            }
            .onChange(of: active) { _, on in
                if !on { cancel() }
            }
            .onChange(of: reduceMotion) { _, on in
                if on { flights.removeAll() }
            }
            .task(id: active && !reduceMotion && !voiceOver) { await nudge() }
        }
    }

    private func progress(_ size: CGSize) -> CGFloat { SwipeMotion.progress(drag, in: size) }

    /// 다음 사진은 뒤에 깔려 있다가 앞 사진이 비켜난 만큼 밝아지고 커진다.
    private func deck(_ size: CGSize) -> some View {
        let current = model.current
        let shots = [model.upcoming, current].compactMap { $0 }
        let lift = min(1, abs(drag.width) / (size.width * 0.5))
        return ForEach(shots) { shot in
            let top = shot == current
            let shown = top && active
            let x = top && showsEdge ? drag.width : 0
            CardView(shot: shot, size: size, isShown: shown, x: x, live: shown, held: held, muted: $muted)
                .scaleEffect(top ? zoom : (reduceMotion ? 1 : 0.9 + 0.05 * lift), anchor: top ? zoomAnchor : .center)
                .opacity(top ? 1 : min(1, lift * 2.4))
                .rotationEffect(top && !reduceMotion ? SwipeMotion.tilt(drag.width, anchor: anchor, in: size) : .zero, anchor: anchor)
                .offset(top ? drag : .zero)
                // 사진마다 따로 달아, 넘긴 사진과 함께 사라지고 다음 사진에 남지 않는다.
                .overlay { SwipeSign(x: x, photo: shot.rect(in: size), size: size, armed: armed) }
                .transition(.identity)
                .accessibilityElement(children: shot.kind == .video ? .contain : .ignore)
                // 스미는 색은 사진보다 넓게 그린다. 영역을 정해 두지 않으면 VoiceOver가 사진을 화면보다 크게 잡아 버튼을 가린다.
                // 동영상은 영상 아래의 재생 막대까지 넣어야 막대가 짚인다.
                .contentShape(.accessibility, Path(shot.kind == .video ? CGRect(origin: .zero, size: size) : shot.rect(in: size)))
                .accessibilityLabel(String(localized: shot.kind == .video ? "video.item" : "photo.item"))
                .accessibilityValue(shot.date?.formatted(date: .abbreviated, time: .shortened) ?? "")
                .accessibilityAddTraits(.isImage)
                .accessibilityActions {
                    Button("library.keep") { if canAct(on: shot) { send(.kept, in: size) } }
                    Button("common.delete") { if canAct(on: shot) { send(.trashed, in: size) } }
                    if model.hasPrevious {
                        Button("feed.previous") { if canAct(on: shot) { previous(in: size) } }
                    }
                }
                .accessibilityHidden(!shown)
        }
    }

    private func canAct(on shot: Shot) -> Bool {
        active && !model.isFinished && !pinching && touch == .idle && model.current?.id == shot.id
    }

    // MARK: - 한 손가락

    private func stroke(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touching) { _, on, _ in on = true }
            .onChanged { value in changed(value, in: size) }
            .onEnded { value in ended(value, in: size) }
    }

    private func changed(_ value: DragGesture.Value, in size: CGSize) {
        guard active, !pinching else { return }
        if touch == .idle {
            touch = .pending
            began = model.current?.id
            beginHold(at: value.startLocation, in: size)
        }
        if model.current?.id != began, touch != .ignored {
            cancel()
            touch = .ignored
        }
        if touch == .pending, SwipeMotion.moves(value.translation) {
            hold?.cancel()
            anchor = UnitPoint(x: value.startLocation.x / size.width, y: value.startLocation.y / size.height)
            touch = .card
            showsEdge = true
        }
        switch touch {
        case .card:
            drag = value.translation
            // 경계에서 손이 떨려도 진동이 되풀이되지 않게 풀리는 자리를 더 안쪽에 둔다.
            let ready = progress(size) >= (armed ? 0.78 : 1)
            if ready != armed {
                armed = ready
                if ready { Haptic.armed.play() }
            }
        case .look:
            moveLook(to: value.location, in: size)
        default: break
        }
    }

    private func ended(_ value: DragGesture.Value, in size: CGSize) {
        hold?.cancel()
        guard active, !pinching, model.current?.id == began else {
            cancel()
            return
        }
        switch touch {
        case .pending: tap(at: value.location, in: size)
        case .card:
            if let decision = SwipeMotion.result(value.translation, predicted: value.predictedEndTranslation, in: size) {
                send(decision, velocity: value.velocity, in: size)
            } else {
                settle(value.velocity)
            }
        case .look: endLook()
        default: break
        }
        touch = .idle
        armed = false
    }

    private func cancel() {
        hold?.cancel()
        if touch == .look { endLook() }
        settle(.zero)
        touch = .idle
        armed = false
    }

    /// 덜 민 사진은 살짝 지나쳤다가 제자리에 붙는다.
    private func settle(_ velocity: CGSize) {
        guard drag != .zero else { return }
        let distance = -drag.width
        let speed = abs(distance) > 8 ? max(-12, min(12, velocity.width / distance)) : 0
        let back = { damping in Animation.interpolatingSpring(mass: 1, stiffness: 320, damping: damping, initialVelocity: speed) }
        // 색과 표시까지 제자리를 지나치면 반대쪽 표시가 비친다. 사진보다 먼저 적어야 따로 움직인다.
        withAnimation(reduceMotion ? nil : back(36)) { showsEdge = false }
        withAnimation(reduceMotion ? nil : back(21)) { drag = .zero }
    }

    private func tap(at point: CGPoint, in size: CGSize) {
        guard point.x < size.width * 0.28 else {
            anchor = UnitPoint(x: 0.5, y: 0.2)
            send(.kept, in: size)
            return
        }
        previous(in: size)
    }

    private func previous(in size: CGSize) {
        guard model.hasPrevious else {
            settle(.zero)
            return
        }
        model.previous()
        Haptic.pass.play()
        enter(from: 1, in: size)
    }

    /// 버리면 왼쪽, 남기면 오른쪽으로 나간다. 저장하지 못하면 제자리로 돌아온다.
    private func send(_ decision: PhotoDecision, velocity: CGSize = .zero, in size: CGSize) {
        guard let shot = model.current else {
            settle(velocity)
            return
        }
        let side: CGFloat = decision == .trashed ? -1 : 1
        let from = drag
        let ran = armed
        var moved = false
        withAnimation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.3)) {
            moved = decision == .trashed ? model.trash() : model.pass()
            if moved { drag = .zero }
        }
        guard moved else {
            settle(velocity)
            return
        }
        // 기준을 넘을 때 이미 울렸으면 놓을 때는 울리지 않는다.
        if !ran { (decision == .trashed ? Haptic.drop : .pass).play() }
        // 눌러서 넘긴 사진은 색과 표시 없이 나간다.
        let shows = touch == .card || decision == .trashed
        guard !reduceMotion || shows else { return }
        let reach = size.width * 1.55 - side * from.width
        let speed = min(3600, max(1100, side * velocity.width))
        let slope = velocity == .zero ? -0.06 : max(-0.7, min(0.7, velocity.height / max(300, abs(velocity.width))))
        flights.append(Flight(shot: shot, from: from,
                              to: CGSize(width: side * size.width * 1.55, height: from.height + slope * reach),
                              anchor: anchor, speed: speed / reach, showsEdge: shows, armed: ran))
    }

    /// 나갔던 쪽에서 돌아와 자리를 잡는다.
    private func enter(from side: CGFloat, in size: CGSize) {
        guard !reduceMotion else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            showsEdge = false
            anchor = UnitPoint(x: 0.5, y: 0.2)
            drag = CGSize(width: side * size.width * 1.15, height: -20)
        }
        Task {
            try? await Task.sleep(for: .milliseconds(17))
            guard touch == .idle || touch == .pending else { return }
            withAnimation(.spring(duration: 0.42, bounce: 0.24)) { drag = .zero }
        }
    }

    /// 처음 한 번, 사진이 좌우로 살짝 움직이며 버리기와 남기기를 보여 준다. 손을 대면 멈춘다.
    private func nudge() async {
        let key = "deck_nudged"
        guard active, !reduceMotion, !voiceOver, !UserDefaults.standard.bool(forKey: key) else { return }
        try? await Task.sleep(for: .milliseconds(700))
        for x in [-80, 80, 0] as [CGFloat] {
            if Task.isCancelled { settle(.zero) }
            guard !Task.isCancelled, touch == .idle, let shot = model.current, photos.seen.photo(shot.id) != nil else { return }
            UserDefaults.standard.set(true, forKey: key)
            showsEdge = true
            withAnimation(.spring(duration: 0.55, bounce: 0.2)) { drag = CGSize(width: x, height: 0) }
            try? await Task.sleep(for: .milliseconds(720))
        }
    }

    // MARK: - 누르고 크게 보기

    private func beginHold(at point: CGPoint, in size: CGSize) {
        hold?.cancel()
        hold = Task {
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled, touch == .pending, let shot = model.current else { return }
            if shot.kind == .video {
                held = true
            } else {
                let rect = shot.rect(in: size)
                zoomAnchor = UnitPoint(x: min(rect.maxX, max(rect.minX, point.x)) / size.width,
                                       y: min(rect.maxY, max(rect.minY, point.y)) / size.height)
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { zoom = 2.6 }
            }
            settle(.zero)
            look = point
            touch = .look
            Haptic.check.play()
        }
    }

    /// 손가락을 옮기면 그쪽이 보이도록 확대한 자리를 따라 옮긴다.
    private func moveLook(to point: CGPoint, in size: CGSize) {
        guard let last = look, !held else { return }
        zoomAnchor = UnitPoint(x: min(1, max(0, zoomAnchor.x + (point.x - last.x) / size.width * 1.6)),
                               y: min(1, max(0, zoomAnchor.y + (point.y - last.y) / size.height * 1.6)))
        look = point
    }

    private func endLook() {
        look = nil
        held = false
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { zoom = 1 }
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
                zoom = min(5, max(0.5, value.magnification))
            }
            .onEnded { value in
                if active, value.magnification < 0.8 { onPinch() }
                endPinch()
            }
    }

    private func endPinch() {
        pinching = false
        // 먼저 뗀 손가락 뒤에 남은 손가락이 새 손짓을 시작하지 않게 한다.
        touch = touching ? .ignored : .idle
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) { zoom = 1 }
    }
}

private struct SwipeTint: View, Animatable {
    var x: CGFloat
    let size: CGSize
    var animatableData: CGFloat { get { x } set { x = newValue } }

    var body: some View {
        let color = x < 0 ? Color(red: 0.80, green: 0.12, blue: 0.16) : Color(red: 0.05, green: 0.52, blue: 0.30)
        EllipticalGradient(stops: (0...16).map { step in
            let t = Double(step) / 16
            return .init(color: color.opacity(0.66 * pow((1 + cos(.pi * t)) / 2, 1.6)), location: t)
        })
        .frame(width: size.width * 0.66 * 2, height: size.height * 0.58 * 2)
        // 사진이 움직여도 빛의 가운데는 화면 가장자리에 머문다.
        .position(x: (x < 0 ? 0 : size.width) - x, y: size.height / 2)
        .opacity(SwipeMotion.tint(x, in: size))
        .allowsHitTesting(false)
    }
}

private struct SwipeSign: View, Animatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var x: CGFloat
    let photo: CGRect
    let size: CGSize
    let armed: Bool
    var animatableData: CGFloat { get { x } set { x = newValue } }

    var body: some View {
        let pull = SwipeMotion.progress(CGSize(width: x, height: 0), in: size)
        Group {
            if x < 0 { bin(open: pull) } else {
                Image(systemName: "checkmark").clipShape(Rectangle().scale(x: 1 - pow(1 - pull, 2.2), anchor: .leading))
            }
        }
        .font(.system(size: 32, weight: .semibold))
        .foregroundStyle(.white)
        .compositingGroup()
        .shadow(color: .black.opacity(0.35), radius: 7, y: 1)
        .animation(.spring(duration: 0.28, bounce: 0.35)) { $0.scaleEffect(armed && !reduceMotion ? 1.1 : 1) }
        .opacity(min(1, max(0, (abs(x) - SwipeMotion.slop) / 40)))
        .position(x: SwipeMotion.sign(x, photo: photo, in: size), y: size.height / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 시스템 휴지통 기호를 뚜껑 막대 바로 아래에서 둘로 잘라 뚜껑만 연다.
    private func bin(open: CGFloat) -> some View {
        let cut: CGFloat = 0.296
        let hinge = UnitPoint(x: 0.12, y: cut)
        let turn = Angle.degrees(-20 * open)
        let symbol = Image(systemName: "trash.fill")
        return ZStack {
            // 막대가 통보다 넓어, 양옆도 통 너비로 자르지 않으면 통 위에 막대의 실금이 남는다.
            symbol.clipShape(Rectangle().scale(x: 0.7, y: 1 - cut, anchor: .bottom))
            // 자른 뒤에 돌리면 자른 변이 계단처럼 깨진다.
            symbol.rotationEffect(turn, anchor: hinge)
                .clipShape(Rectangle().scale(y: cut, anchor: .top).rotation(turn, anchor: hinge))
                .offset(y: -2.5 * open)
        }
    }
}
