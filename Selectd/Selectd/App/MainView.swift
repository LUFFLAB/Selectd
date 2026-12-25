import Photos
import PhotosUI
import StoreKit
import SwiftUI
import WidgetKit

/// 홈이나 정리 탭에서 고르면 정리 화면이 그 위를 덮고, 나가면 고르던 자리로 돌아간다.
struct MainView: View {
    enum Place: Hashable { case home, deck, settings, trash }
    /// 홈에서 여는 화면
    enum Route: Hashable {
        case scenes(SceneSource)
        case grid(String)
    }

    @Environment(PhotoLibraryService.self) private var photos
    @Environment(DecisionManager.self) private var decisions
    @Environment(ReviewRequestManager.self) private var reviews
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @State private var model: FeedModel
    @State private var place = Place.home
    @State private var path: [Route] = []
    @State private var isSorting = false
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
                // 사진이 커지는 동안 다른 탭을 누르면 나갈 때 엉뚱한 탭으로 돌아간다.
                tabs.allowsHitTesting(!isResting && hero == nil && !showsDeck)
                    .accessibilityHidden(showsDeck)
                    .environment(\.isCovered, showsDeck)
            }
            if showsDeck { deck.transition(.opacity) }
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
            switch phase {
            case .active:
                if decisions.refresh(), photos.hasLoaded { model.update(photos.index) }
                photos.refresh()
            case .background: WidgetCenter.shared.reloadAllTimelines()
            default: break
            }
        }
        .task(id: photos.revision) {
            await photos.load()
            guard !Task.isCancelled else { return }
            model.update(photos.index)
            // 정리할 사진이 없어졌으면, 나중에 사진이 들어와도 정리 화면이 저절로 열리지 않게 한다.
            if !showsDeck { isSorting = false }
            // 보던 묶음이 사라지거나 나뉘었으면 다른 묶음의 격자에 두지 않는다.
            if let sheet, sheet.roll != model.rollID || model.index.rolls[sheet.roll] == nil { self.sheet = nil }
            path.removeAll { if case .grid(let id) = $0 { model.index.rolls[id] == nil } else { false } }
            await photos.explore()
        }
        .onChange(of: model.finishes) {
            guard isSorting else { return }
            sheet = nil
            isSorting = false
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
        .photoError($decisions.failure)
        // 정리 화면은 밝은 모드에서도 검은색이라 시계와 배터리를 희게 한다.
        .preferredColorScheme(showsDeck && sheet == nil ? .dark : appearance.scheme)
    }

    private var showsDeck: Bool { isSorting && !model.isFinished && model.current != nil }

    private var tabs: some View {
        TabView(selection: $place) {
            Tab("tab.home", systemImage: "house", value: Place.home) { home }
            Tab("tab.deck", systemImage: "rectangle.stack", value: Place.deck) { sort }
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
            HomeView(model: model, active: place == .home && !showsDeck, open: open, go: { path.append($0) }, openCalendar: { place = .deck })
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .scenes(let source): LookAlikesView(model: model, source: source)
                    case .grid(let id):
                        if let roll = model.index.rolls[id] {
                            RollGridView(model: model, roll: roll, burst: nil, focus: nil, hidden: nil, onLand: { _ in },
                                         open: { shot, rect in open(id, shot, rect) }, leave: { path = [] }, close: nil)
                        }
                    }
                }
        }
    }

    /// 정리 탭. 언제 눌러도 날짜를 고르는 화면이 열리고, 하던 묶음은 아래에 붙어 있다.
    private var sort: some View {
        NavigationStack {
            // 사진을 읽기 전에 열면 마지막 달의 자리를 알 수 없어, 읽은 뒤에 다시 만든다.
            CalendarView(model: model, open: open).id(photos.hasLoaded)
        }
    }

    private func leave(to next: Place) {
        withAnimation(.easeOut(duration: 0.22)) { isSorting = false }
        place = next
    }

    private var deck: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            FeedView(model: model, active: sheet == nil && hero == nil, onStage: { stage = $0 }, openGrid: spread,
                     trashed: decisions.trashed(in: photos.assets).count, isFromHome: place == .home,
                     leave: { leave(to: place) }, openTrash: { leave(to: .trash) })
                .opacity(hero == nil ? 1 : 0)
                .allowsHitTesting(sheet == nil && hero == nil)
                .accessibilityHidden(sheet != nil)
            if let sheet, let roll = model.index.rolls[sheet.roll] {
                NavigationStack {
                    RollGridView(model: model, roll: roll, burst: sheet.burst, focus: sheet.focus, hidden: hero?.id, onLand: land,
                                 open: { shot, rect in grow(to: roll.id, shot: shot, from: rect) }, leave: fold, close: fold)
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: - 화면 사이를 오가는 사진

    /// 사진이 무대에서 차지한 자리
    private func spot(of shot: Shot) -> CGRect {
        shot.rect(in: stage.size).offsetBy(dx: stage.minX, dy: stage.minY)
    }

    /// 홈이나 달력에서 누른 사진이 커지며 정리 화면으로 이어진다.
    private func open(_ roll: String, _ shot: String?, _ rect: CGRect) {
        guard hero == nil else { return }
        model.open(roll, shot: shot)
        guard let first = model.current else { return }
        sheet = nil
        // 정리 화면을 아직 한 번도 그리지 않았으면 사진이 갈 자리를 모른다.
        guard !reduceMotion, rect.width > 0, stage.width > 0 else {
            isSorting = true
            return
        }
        hero = Hero(id: first.id, rect: rect, radius: 12)
        withAnimation(.easeOut(duration: 0.22)) { veil = 1 }
        withAnimation(.snappy(duration: 0.32, extraBounce: 0)) {
            hero?.rect = spot(of: first)
            hero?.radius = 0
        } completion: {
            // 커지는 사이 사진 앱에서 지워졌을 수 있다.
            isSorting = !model.isFinished && model.current != nil
            veil = 0
            hero = nil
        }
    }

    /// 보던 사진이 격자의 제 칸으로 들어간다.
    private func spread(_ burst: FeedModel.Burst?) {
        guard hero == nil, let roll = model.rollID, let shot = model.current else { return }
        if !reduceMotion { hero = Hero(id: shot.id, rect: spot(of: shot), radius: 0) }
        withAnimation(.easeOut(duration: 0.22)) { sheet = Sheet(roll: roll, burst: burst, focus: shot.id) }
        guard !reduceMotion else { return }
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
        guard !reduceMotion else { fold(); return }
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
