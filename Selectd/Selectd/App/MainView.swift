import Photos
import PhotosUI
import StoreKit
import SwiftUI

/// 홈에서 고르고 넘기기에서 정한다. 메뉴는 정리하는 동안에도 그대로 있어 언제든 다른 곳으로 갈 수 있다.
struct MainView: View {
    enum Place: Hashable { case home, deck, settings, trash }
    /// 홈에서 여는 화면
    enum Route: Hashable {
        case calendar, lookAlikes
        case grid(String)
    }

    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(ReviewRequestManager.self) private var reviews
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scene
    @State private var model: FeedModel
    @State private var place = Place.home
    @State private var path: [Route] = []
    @State private var sheet: Sheet?
    @State private var stage = CGRect.zero
    @State private var hero: Hero?
    /// 연달아 탭하다 묶음이 끝나면 남은 탭이 홈의 다른 묶음을 열지 않게 잠깐 막는다.
    @State private var isResting = false
    /// 사진이 커지는 동안 홈을 덮는 검은 막
    @State private var veil = 0.0

    /// 넘기기 위에 펼친 격자
    struct Sheet {
        let roll: String
        let burst: FeedModel.Burst?
        let focus: String?
    }

    /// 화면이 바뀌는 동안 자리를 옮기는 사진
    struct Hero: Equatable {
        let id: String
        var rect: CGRect
        var radius: CGFloat
    }

    init(decisions: DecisionManager, seen: SeenPhotos) {
        _model = State(initialValue: FeedModel(decisions: decisions, seen: seen))
    }

    var body: some View {
        @Bindable var decisions = decisions
        ZStack {
            if photos.hasLoaded, photos.index.rolls.isEmpty {
                Color.black.ignoresSafeArea()
                EmptyLibraryView()
            } else {
                tabs
            }
            Color.black.opacity(veil).ignoresSafeArea().allowsHitTesting(false)
            if let hero {
                ShotImage(id: hero.id, size: .full, fill: true)
                    .frame(width: hero.rect.width, height: hero.rect.height)
                    .clipShape(.rect(cornerRadius: hero.radius))
                    .position(x: hero.rect.midX, y: hero.rect.midY)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .onAppear { PHPhotoLibrary.shared().register(photos) }
        .onDisappear { PHPhotoLibrary.shared().unregisterChangeObserver(photos) }
        .onChange(of: scene) { _, phase in
            if phase == .active { photos.refresh() }
        }
        .task(id: photos.revision) {
            await photos.load()
            guard !Task.isCancelled else { return }
            model.update(photos.index)
            // 보던 묶음이 사라지거나 나뉘었으면 다른 묶음의 격자에 두지 않는다.
            if let sheet, sheet.roll != model.rollID || model.index.rolls[sheet.roll] == nil { self.sheet = nil }
            path.removeAll { if case .grid(let id) = $0 { model.index.rolls[id] == nil } else { false } }
            await photos.explore()
        }
        .onChange(of: model.finishes) {
            guard place == .deck else { return }
            sheet = nil
            place = .home
            isResting = true
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                isResting = false
            }
            // 묶음을 다 끝냈을 때만 평가를 부탁한다. 중간에 나가는 사람은 붙잡지 않는다.
            guard reviews.shouldRequestReview else { return }
            requestReview()
            reviews.didRequestReview()
        }
        .onChange(of: place) { _, place in
            if place == .deck { model.resume() }
        }
        .photoError($decisions.failure)
    }

    private var tabs: some View {
        TabView(selection: $place) {
            Tab("tab.home", systemImage: "house", value: Place.home) { home }
            Tab("tab.deck", systemImage: "rectangle.stack", value: Place.deck) { deck }
            Tab("tab.settings", systemImage: "gearshape", value: Place.settings) { SettingsView() }
            Tab("tab.trash", systemImage: "trash", value: Place.trash, role: Self.apart) { TrashView() }
                .badge(decisions.trashed(in: photos.assets).count)
        }
        .tint(.primary)
    }

    /// 휴지통은 메뉴 오른쪽에 따로 떨어뜨린다. iOS 26에는 검색 자리만 떨어져 있어 그 자리를 쓴다.
    private static var apart: TabRole {
        if #available(iOS 27, *) { .prominent } else { .search }
    }

    private var home: some View {
        NavigationStack(path: $path) {
            HomeView(model: model, active: place == .home, open: open, go: { path.append($0) })
                .allowsHitTesting(!isResting)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .calendar: CalendarView(model: model, open: open)
                    case .lookAlikes: LookAlikesView(model: model)
                    case .grid(let id):
                        if let roll = model.index.rolls[id] {
                            RollGridView(model: model, roll: roll, burst: nil, focus: nil, hidden: nil, onLand: { _ in },
                                         open: { shot, rect in open(id, shot, rect) }, leave: { path = [] }, close: nil)
                        }
                    }
                }
        }
    }

    private var deck: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.isFinished || model.current == nil {
                Text("sort.finished").font(.headline).foregroundStyle(.white)
            } else {
                FeedView(model: model, active: place == .deck && sheet == nil && hero == nil, onStage: { stage = $0 },
                         openGrid: spread,
                         trashed: decisions.trashed(in: photos.assets).count, home: { place = .home }, openTrash: { place = .trash })
                    .opacity(hero == nil ? 1 : 0)
                    .allowsHitTesting(sheet == nil && hero == nil)
                    .accessibilityHidden(sheet != nil)
            }
            if let sheet, let roll = model.index.rolls[sheet.roll] {
                NavigationStack {
                    RollGridView(model: model, roll: roll, burst: sheet.burst, focus: sheet.focus, hidden: hero?.id, onLand: land,
                                 open: { shot, rect in grow(to: roll.id, shot: shot, from: rect) }, leave: fold, close: fold)
                }
                .transition(.opacity)
            }
        }
        // 사진을 미는 동안에는 메뉴를 접고, 화면 아래 두 끝에 홈과 휴지통만 남긴다.
        .toolbarVisibility(model.isFinished || model.current == nil ? .visible : .hidden, for: .tabBar)
    }

    // MARK: - 화면 사이를 오가는 사진

    /// 사진이 무대에서 차지한 자리
    private func spot(of shot: Shot) -> CGRect {
        shot.rect(in: stage.size).offsetBy(dx: stage.minX, dy: stage.minY)
    }

    /// 홈이나 달력에서 누른 사진이 커지며 넘기기로 이어진다.
    private func open(_ roll: String, _ shot: String?, _ rect: CGRect) {
        guard hero == nil else { return }
        model.open(roll, shot: shot)
        guard let first = model.current else { return }
        sheet = nil
        // 넘기기를 아직 한 번도 그리지 않았으면 사진이 갈 자리를 모른다.
        guard rect.width > 0, stage.width > 0 else {
            place = .deck
            return
        }
        hero = Hero(id: first.id, rect: rect, radius: 12)
        withAnimation(.easeOut(duration: 0.22)) { veil = 1 }
        withAnimation(.snappy(duration: 0.32, extraBounce: 0)) {
            hero?.rect = spot(of: first)
            hero?.radius = 0
        } completion: {
            place = .deck
            veil = 0
            hero = nil
        }
    }

    /// 보던 사진이 격자의 제 칸으로 들어간다.
    private func spread(_ burst: FeedModel.Burst?) {
        guard hero == nil, let roll = model.rollID, let shot = model.current else { return }
        hero = Hero(id: shot.id, rect: spot(of: shot), radius: 0)
        withAnimation(.easeOut(duration: 0.22)) { sheet = Sheet(roll: roll, burst: burst, focus: shot.id) }
        // 내려앉을 칸이 없으면 그대로 사라진다.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if hero != nil, landings == 0 { withAnimation(.easeOut(duration: 0.15)) { hero = nil } }
        }
    }

    @State private var landings = 0

    private func land(_ rect: CGRect) {
        // 목록이 자리를 잡는 동안 칸의 위치가 바뀌면 새 위치로 이어 간다.
        guard let current = hero, !growing, rect.width > 0, current.rect != rect else { return }
        landings += 1
        let turn = landings
        withAnimation(.snappy(duration: 0.36, extraBounce: 0.02)) {
            hero?.rect = rect
            hero?.radius = 5
        } completion: {
            guard turn == landings else { return }
            hero = nil
            landings = 0
        }
    }

    @State private var growing = false

    private func grow(to roll: String, shot: String, from rect: CGRect) {
        guard hero == nil else { return }
        model.open(roll, shot: shot)
        guard let first = model.current else { return }
        hero = Hero(id: first.id, rect: rect, radius: 5)
        growing = true
        withAnimation(.easeOut(duration: 0.24)) { sheet = nil }
        withAnimation(.snappy(duration: 0.34, extraBounce: 0)) {
            hero?.rect = spot(of: first)
            hero?.radius = 0
        } completion: {
            hero = nil
            growing = false
        }
    }

    private func fold() { withAnimation(.easeOut(duration: 0.22)) { sheet = nil } }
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
