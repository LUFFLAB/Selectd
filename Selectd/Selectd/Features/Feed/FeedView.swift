import Photos
import StoreKit
import SwiftUI

struct FeedView: View {
    let model: FeedModel
    let active: Bool
    let onStage: (CGRect) -> Void
    let openGrid: () -> Void
    let openCalendar: () -> Void

    @Environment(PhotoLibraryService.self) private var photos
    @Environment(ReviewRequestManager.self) private var reviews
    @Environment(\.requestReview) private var requestReview
    @State private var armed = false
    /// 휴지통을 눌러 버린 사진. 왼쪽으로 밀었을 때와 똑같이 날아간다.
    @State private var thrown: [Shot] = []
    @State private var adding: AlbumTarget?
    @State private var sharing: ShareItems?
    @State private var preparing = false
    @State private var error: String?
    @State private var quietUntil = Date.distantPast
    @State private var added: AlbumAddition?

    struct AlbumTarget: Identifiable {
        let id = UUID()
        let assets: [PHAsset]
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let years = model.yearsAgo {
                Text(yearsAgo(years))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 18)
                    .frame(height: 22, alignment: .top)
            }
            FeedStage(model: model, active: active && adding == nil && sharing == nil, armed: $armed, thrown: $thrown,
                      quietUntil: $quietUntil, onPinch: openGrid)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onStage($0) }
                .overlay(alignment: .bottom) { albumReceipt }
            footer
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onChange(of: model.position, initial: true) { _, _ in warm() }
        .onChange(of: model.position) { _, position in
            reviews.recordSwipe()
            if position == .end, reviews.shouldRequestReview {
                requestReview()
                reviews.didRequestReview()
            }
        }
        .sheet(item: $adding) { target in
            AlbumPickerSheet(assets: target.assets) { addition in
                Haptic.circle.play()
                withAnimation(.snappy) { added = addition }
            }
            .presentationBackground(Color.canvas)
        }
        .sheet(item: $sharing) { ActivitySheet(items: $0.files).presentationDetents([.medium, .large]) }
        .photoError($error)
    }

    /// 앞으로 볼 다섯 장면을 미리 읽어 연달아 탭해도 빈 화면이 나오지 않게 한다.
    private func warm() {
        let (pages, here) = model.nearby(5)
        let near = pages.dropFirst(max(0, here - 1))
        photos.warm(near.filter { $0.shots.count <= 4 }.flatMap { $0.shots.map(\.id) }, .full)
        photos.warm(near.filter { $0.shots.count > 2 }.flatMap { $0.shots.map(\.id) }, .cell)
    }

    // MARK: - 위

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: openCalendar) {
                HStack(spacing: 6) {
                    title.font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(.white.opacity(0.55))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("calendar.title")
            Spacer(minLength: 0)
            if model.position != .end { gridButton }
            menu
        }
        .foregroundStyle(.white)
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .frame(height: 52)
    }

    private var gridButton: some View {
        Button(action: openGrid) {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.3x3.fill").font(.footnote)
                Text(model.remaining, format: .number)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy(duration: 0.2), value: model.remaining)
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
        .accessibilityLabel("moments.grid")
        .accessibilityValue("\(model.remaining)")
    }

    @ViewBuilder
    private var title: some View {
        switch model.roll?.id {
        case Roll.screenshotsID: Text("sort.screenshots")
        case Roll.videosID: Text("media.videos")
        default:
            if let day = model.roll?.day {
                Text(dayTitle(day))
            } else {
                Text("photo.item")
            }
        }
    }

    private var menu: some View {
        let targets = subjects
        let favorite = targets.count == 1 && photos.assets[targets[0]]?.isFavorite == true
        return Menu {
            if targets.count == 1 {
                Button(favorite ? "feed.unfavorite" : "home.action.favorite", systemImage: favorite ? "heart.slash" : "heart") {
                    let id = targets[0]
                    Task {
                        do { try await photos.setFavorite(!favorite, for: id) } catch { self.error = error.localizedDescription }
                    }
                }
            }
            Button("library.add", systemImage: "rectangle.stack.badge.plus") {
                adding = AlbumTarget(assets: targets.compactMap { photos.assets[$0] })
            }
            Button("feed.share", systemImage: "square.and.arrow.up") {
                preparing = true
                Task {
                    do { sharing = ShareItems(files: try await photos.originals(targets)) } catch { self.error = error.localizedDescription }
                    preparing = false
                }
            }
        } label: {
            Group {
                if preparing {
                    ProgressView()
                } else {
                    Image(systemName: "ellipsis").font(.body.weight(.semibold))
                }
            }
            .frame(width: 40, height: 40)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .disabled(targets.isEmpty || preparing)
        .accessibilityLabel("common.more")
    }

    /// 한 장이면 그 사진, 장면이면 동그라미 친 컷
    private var subjects: [String] {
        guard let page = model.page else { return model.kept.map(\.id) }
        guard page.single == nil else { return page.shots.map(\.id) }
        let circled = page.shots.map(\.id).filter { model.isCircled($0, in: page) }
        return circled.isEmpty ? page.shots.map(\.id) : circled
    }

    @ViewBuilder
    private var albumReceipt: some View {
        if let addition = added {
            HStack(spacing: 14) {
                Text(String(format: String(localized: "library.added"), addition.albumCount))
                    .font(.subheadline.weight(.medium))
                Button("home.action.undo") {
                    withAnimation(.snappy) { added = nil }
                    Task {
                        do { try await photos.undo(addition) } catch { self.error = error.localizedDescription }
                    }
                }
                .font(.subheadline.weight(.bold))
                .buttonStyle(.plain)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(height: 46)
            .glassEffect(.regular.interactive(), in: Capsule())
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: addition) {
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { withAnimation(.snappy) { added = nil } }
            }
        }
    }

    // MARK: - 아래

    private var footer: some View {
        let isSheet = model.page != nil && model.page?.single == nil
        return HStack(spacing: 10) {
            trashButton
                .opacity(model.position == .end ? 0 : 1)
            // 자리를 비워 두어 필름과 버튼이 움직이지 않게 한다.
            Button(action: undo) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(canUndo ? 1 : 0)
            .disabled(!canUndo)
            .accessibilityLabel("home.action.undo")

            FilmStrip(model: model).frame(height: 54)

            if isSheet || model.position == .end {
                Button {
                    model.pass()
                    Haptic.pass.play()
                } label: {
                    Image(systemName: "arrow.right")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("feed.next")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 66)
    }

    private var canUndo: Bool { model.decisions.lastChange != nil }

    /// 숫자는 언제나 사진에 그려진 X, 또는 누르면 그려질 X의 개수다.
    private var trashButton: some View {
        let marked = model.dropping.count
        let count = marked > 0 ? marked : model.crossable
        let hot = armed || marked > 0
        return Button(action: drop) {
            Group {
                if marked == 0, count > 0 {
                    GreaseCross().stroke(Color.cut, style: StrokeStyle(lineWidth: 3.2, lineCap: .round)).frame(width: 18, height: 18)
                } else {
                    Image(systemName: hot ? "trash.fill" : "trash").font(.title3.weight(.medium))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(hot ? .regular.tint(.cut).interactive() : .regular.interactive(), in: Circle())
        .overlay(alignment: .topTrailing) {
            if count > 0 {
                Text(count, format: .number)
                    .font(.footnote.weight(.bold).monospacedDigit())
                    .foregroundStyle(.black)
                    .contentTransition(.numericText())
                    .padding(.horizontal, 6)
                    .frame(minWidth: 21, minHeight: 21)
                    .background(.white, in: Capsule())
                    .offset(x: 7, y: -5)
                    .allowsHitTesting(false)
            }
        }
        .scaleEffect(armed ? 1.18 : 1)
        .animation(.snappy(duration: 0.18), value: armed)
        .animation(.snappy(duration: 0.2), value: count)
        .disabled(!model.canDrop)
        .accessibilityLabel("common.delete")
        .accessibilityValue(count > 0 ? "\(count)" : "")
    }

    private func drop() {
        // 연달아 누른 손가락이 아직 보지 못한 다음 사진까지 버리지 않게 한다.
        guard let page = model.page, Date.now >= quietUntil else { return }
        if let shot = page.single {
            guard photos.seen.contains(shot.id) else { return }
            quietUntil = .now.addingTimeInterval(0.35)
            Haptic.drop.play()
            thrown = [shot]
        } else if model.dropping.isEmpty {
            quietUntil = .now.addingTimeInterval(0.35)
            model.dropMarked()
            Haptic.cut.play()
        } else {
            quietUntil = .now.addingTimeInterval(0.8)
            Haptic.drop.play()
            thrown = page.shots.filter { model.cuts.contains($0.id) }
        }
    }

    private func undo() {
        withAnimation(.snappy(duration: 0.3)) { _ = model.undo() }
        Haptic.undo.play()
    }
}

/// 올해가 아니면 요일 대신 연도를 보여 준다.
func dayTitle(_ day: Date) -> String {
    Calendar.current.isDate(day, equalTo: .now, toGranularity: .year)
        ? day.formatted(.dateTime.month(.wide).day().weekday(.abbreviated))
        : day.formatted(.dateTime.year().month(.abbreviated).day())
}

func yearsAgo(_ years: Int) -> String {
    String(format: String(localized: "feed.yearsAgo"), years)
}

struct ShareItems: Identifiable {
    let id = UUID()
    let files: [URL]
}

struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension View {
    func photoError(_ message: Binding<String?>) -> some View {
        alert("library.error", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("common.done", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
