import Photos
import PhotosUI
import SwiftUI

/// 사진 한 장, 그날의 격자, 달력. 두 손가락으로 오므리면 한 단계씩 멀어진다.
struct MainView: View {
    enum Level { case photo, grid, calendar }

    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(\.scenePhase) private var scene
    @State private var model: FeedModel
    @State private var level = Level.photo
    @State private var stage = CGRect.zero
    @State private var hero: Hero?
    @State private var focus: Focus?

    /// 화면이 바뀌는 동안 자리를 옮기는 사진
    struct Hero: Equatable {
        let id: String
        var rect: CGRect
        var radius: CGFloat
    }

    /// 새 화면에서 사진이 내려앉을 칸을 기다린다.
    struct Focus: Equatable {
        let shot: String
        let roll: String
    }

    init(decisions: DecisionManager) {
        _model = State(initialValue: FeedModel(decisions: decisions))
    }

    var body: some View {
        @Bindable var decisions = decisions
        ZStack {
            Color.black.ignoresSafeArea()
            if photos.hasLoaded, photos.index.rolls.isEmpty {
                EmptyLibraryView()
            } else if model.rollID != nil {
                FeedView(model: model, active: level == .photo && hero == nil, onStage: { stage = $0 },
                         openGrid: { rise(to: .grid) }, openCalendar: { rise(to: .calendar) })
                    .opacity(level == .photo && hero == nil ? 1 : 0)
                    .allowsHitTesting(level == .photo && hero == nil)
                    .accessibilityHidden(level != .photo)
            }
            if level == .grid, let roll = model.roll {
                RollGridView(model: model, roll: roll, focus: focus?.shot, hidden: hero?.id,
                             onLand: land, open: { shot, rect in descend(to: roll.id, shot: shot, from: rect) },
                             openCalendar: { rise(to: .calendar) })
                    .transition(.opacity)
            }
            if level == .calendar {
                CalendarView(model: model, focus: focus?.roll, hidden: hero == nil ? nil : focus?.roll,
                             onLand: land, open: { roll, shot, rect in descend(to: roll, shot: shot, from: rect) },
                             close: { returnToPhoto() })
                    .transition(.opacity)
            }
            if let hero {
                ShotImage(id: hero.id, size: .full, fill: true)
                    .frame(width: hero.rect.width, height: hero.rect.height)
                    .clipShape(.rect(cornerRadius: hero.radius))
                    .position(x: hero.rect.midX, y: hero.rect.midY)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .statusBarHidden(false)
        .onAppear {
            model.isShown = { [photos] in photos.seen.contains($0) }
            PHPhotoLibrary.shared().register(photos)
        }
        .onDisappear { PHPhotoLibrary.shared().unregisterChangeObserver(photos) }
        .onChange(of: scene) { _, phase in
            if phase == .active { photos.refresh() }
        }
        .task(id: photos.revision) {
            await photos.load()
            guard !Task.isCancelled else { return }
            model.update(photos.index)
        }
        .onChange(of: model.finishes) {
            if level == .photo, !photos.index.rolls.isEmpty { rise(to: .calendar) }
        }
        .photoError($decisions.failure)
    }

    // MARK: - 화면 사이를 오가는 사진

    /// 지금 보는 사진이 무대에서 차지한 자리
    private func place(of page: FeedModel.Page, _ shot: Shot) -> CGRect {
        let rect: CGRect
        if page.single != nil {
            rect = shot.rect(in: stage.size)
        } else {
            let layout = SheetLayout(count: page.shots.count, aspect: SheetLayout.aspect(of: page.shots), in: stage.size)
            rect = page.shots.firstIndex(of: shot).map { layout.frames[$0] } ?? .zero
        }
        return rect.offsetBy(dx: stage.minX, dy: stage.minY)
    }

    private func rise(to next: Level) {
        guard hero == nil, let roll = model.roll else { return }
        if level == .photo, let page = model.page, let shot = page.shots.first {
            hero = Hero(id: next == .calendar ? cover(of: roll)?.id ?? shot.id : shot.id, rect: place(of: page, shot), radius: 0)
            focus = Focus(shot: shot.id, roll: roll.id)
        } else {
            focus = Focus(shot: "", roll: roll.id)
        }
        withAnimation(.easeOut(duration: 0.22)) { level = next }
        // 내려앉을 칸이 없으면 그대로 사라진다.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if hero != nil, !landing { withAnimation(.easeOut(duration: 0.15)) { hero = nil } }
        }
    }

    @State private var landing = false
    @State private var landings = 0
    @State private var descending = false

    private func land(_ rect: CGRect) {
        // 목록이 자리를 잡는 동안 칸의 위치가 바뀌면 새 위치로 이어 간다.
        guard let current = hero, !descending, rect.width > 0, current.rect != rect else { return }
        landing = true
        landings += 1
        let turn = landings
        withAnimation(.snappy(duration: 0.36, extraBounce: 0.02)) {
            hero?.rect = rect
            hero?.radius = 5
        } completion: {
            guard turn == landings else { return }
            hero = nil
            landing = false
        }
    }

    private func descend(to roll: String, shot: String?, from rect: CGRect) {
        guard hero == nil else { return }
        model.open(roll, shot: shot)
        guard let page = model.page, let first = page.shots.first(where: { $0.id == shot }) ?? page.shots.first else {
            withAnimation(.easeOut(duration: 0.2)) { level = .photo }
            return
        }
        hero = Hero(id: first.id, rect: rect, radius: 5)
        withAnimation(.easeOut(duration: 0.24)) { level = .photo }
        descending = true
        withAnimation(.snappy(duration: 0.34, extraBounce: 0)) {
            hero?.rect = place(of: page, first)
            hero?.radius = 0
        } completion: {
            hero = nil
            descending = false
        }
    }

    private func returnToPhoto() {
        guard model.page != nil || model.position == .end else { return }
        withAnimation(.easeOut(duration: 0.22)) { level = .photo }
    }

    private func cover(of roll: Roll) -> Shot? { model.cover(of: roll) }
}

/// 고른 사진만 허용한 사람이 앱 안에서 사진을 더 고른다.
struct MorePhotosButton: View {
    static var isNeeded: Bool { PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited }

    var body: some View {
        Button("sort.moreAccess") {
            let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
            guard let root = scene?.keyWindow?.rootViewController else { return }
            PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: root)
        }
    }
}

struct EmptyLibraryView: View {
    var body: some View {
        VStack(spacing: 22) {
            Text("home.empty.noPhotos").font(.title3.weight(.semibold))
            if MorePhotosButton.isNeeded {
                MorePhotosButton().buttonStyle(.glass).controlSize(.large)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}
