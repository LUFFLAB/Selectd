import AppIntents
import Photos
import SwiftUI
import WidgetKit

@main
struct SortWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "sort", provider: SortProvider()) { SortWidgetView(entry: $0) }
            .configurationDisplayName("tab.deck")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}

struct SortEntry: TimelineEntry {
    struct Photo {
        let id: String
        let picture: WidgetPicture
        let title: String
        let left: String
    }
    enum Content {
        case photo(Photo), done
        /// 앱을 먼저 열어야 한다.
        case closed
    }

    let date = Date.now
    let content: Content
    /// 위젯에서 방금 정한 것. 그 뒤에 앱에서 다른 일을 했으면 없다.
    var last: PhotoDecision?

    static func current(_ size: CGSize) async -> SortEntry {
        let access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard access == .authorized || access == .limited, let decisions = DecisionManager.widget() else { return SortEntry(content: .closed) }
        let last = LastTap.id.flatMap { decisions.lastChange?.ids == [$0] ? decisions.decision(for: $0) : nil }
        guard let deck = Deck.next(decisions) else { return SortEntry(content: .done, last: last) }
        // 오프라인이면 iCloud에만 있는 사진은 건너뛴다.
        for asset in deck.photos.prefix(5) {
            guard let picture = await WidgetPicture.fetch(asset, for: size) else { continue }
            let years = Calendar.current.dateComponents([.year], from: deck.day, to: Calendar.current.startOfDay(for: .now))
            let isToday = Calendar.current.date(byAdding: years, to: deck.day) == Calendar.current.startOfDay(for: .now)
            let title = isToday && years.year ?? 0 > 0 ? yearsAgo(years.year ?? 0) : dayTitle(deck.day)
            return SortEntry(content: .photo(Photo(id: asset.localIdentifier, picture: picture, title: title, left: Tally(deck.photos.map { Shot($0) }).left)), last: last)
        }
        return SortEntry(content: .closed)
    }
}

struct SortProvider: TimelineProvider {
    func placeholder(in context: Context) -> SortEntry { SortEntry(content: .done) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (SortEntry) -> Void) {
        let size = context.displaySize
        Task { completion(await SortEntry.current(size)) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<SortEntry>) -> Void) {
        let size = context.displaySize
        Task {
            let entry = await SortEntry.current(size)
            let tomorrow = Calendar.current.dateInterval(of: .day, for: .now)?.end ?? .now
            completion(Timeline(entries: [entry], policy: .after(tomorrow)))
        }
    }
}

/// 위젯에서 마지막으로 정한 사진. 앱에서 정한 것을 위젯에서 되돌리지 않게 한다.
enum LastTap {
    private static let store = UserDefaults(suiteName: DecisionManager.group)
    static var id: String? {
        get { store?.string(forKey: "widget_last") }
        set { store?.set(newValue, forKey: "widget_last") }
    }
}

struct DecideIntent: AppIntent {
    static let title: LocalizedStringResource = "tab.deck"
    static let isDiscoverable = false
    @Parameter(title: "photo.item") var id: String
    @Parameter(title: "library.keep") var keeps: Bool

    init() {}
    init(_ id: String, keeps: Bool) {
        self.id = id
        self.keeps = keeps
    }

    @MainActor func perform() async throws -> some IntentResult {
        // 연달아 눌러도 화면에 나온 사진만 한 번 정한다.
        guard let decisions = DecisionManager.widget(), decisions.decision(for: id) == nil else { return .result() }
        let seen = SeenPhotos()
        seen.show(id, hasPicture: true)
        guard let photo = seen.photo(id) else { return .result() }
        // 누르는 사이 앱에서 먼저 정했으면 그 결정을 덮지 않는다.
        guard keeps ? decisions.keep([id], ifPending: true) : decisions.trash([photo], ifPending: true) else { return .result() }
        if decisions.decision(for: id) == (keeps ? .kept : .trashed) { LastTap.id = id }
        return .result()
    }
}

struct UndoIntent: AppIntent {
    static let title: LocalizedStringResource = "home.action.undo"
    static let isDiscoverable = false

    @MainActor func perform() async throws -> some IntentResult {
        guard let decisions = DecisionManager.widget(), let id = LastTap.id, decisions.lastChange?.ids == [id] else { return .result() }
        if decisions.undo() != nil { LastTap.id = nil }
        return .result()
    }
}

struct SortWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SortEntry

    var body: some View {
        Group {
            switch entry.content {
            case .photo(let photo):
                switch family {
                case .systemSmall: small(photo)
                case .systemMedium: medium(photo)
                default: large(photo)
                }
            case .done:
                VStack(spacing: 14) {
                    Text("sort.finished").font(.headline)
                    undo
                }
            case .closed: Text(verbatim: "Selectd").font(.headline)
            }
        }
        .foregroundStyle(.white)
        // 버튼 사이 자리가 좁아 글자가 더 커지면 잘린다.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .containerBackground(Color(white: 0.06), for: .widget)
    }

    private func large(_ photo: SortEntry.Photo) -> some View {
        VStack(spacing: 10) {
            picture(photo)
            HStack {
                trash(photo)
                Spacer(minLength: 8)
                undo
                caption(photo)
                Spacer(minLength: 8)
                keep(photo)
            }
        }
        .padding(14)
    }

    private func medium(_ photo: SortEntry.Photo) -> some View {
        HStack(spacing: 0) {
            filled(photo).aspectRatio(1, contentMode: .fit)
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    caption(photo, alignment: .leading)
                    Spacer(minLength: 0)
                    undo
                }
                Spacer(minLength: 0)
                HStack {
                    trash(photo)
                    Spacer(minLength: 0)
                    keep(photo)
                }
            }
            .padding(14)
        }
    }

    private func small(_ photo: SortEntry.Photo) -> some View {
        filled(photo)
            .overlay(alignment: .topTrailing) { undo.padding(10) }
            .overlay(alignment: .bottom) {
                HStack {
                    trash(photo, side: 44)
                    Spacer()
                    keep(photo, side: 44)
                }
                .padding(10)
            }
    }

    private func picture(_ photo: SortEntry.Photo) -> some View {
        Image(uiImage: photo.picture.image).resizable().widgetAccentedRenderingMode(.fullColor).aspectRatio(contentMode: .fit)
            .clipShape(.rect(cornerRadius: 10))
            .privacySensitive()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(photo.id)
            .transition(move)
    }

    /// 작은 위젯에서는 사진이 작아지지 않게 가장자리를 조금 자르고 가득 채운다.
    private func filled(_ photo: SortEntry.Photo) -> some View {
        Color.clear
            .overlay {
                Image(uiImage: photo.picture.image).resizable().widgetAccentedRenderingMode(.fullColor).aspectRatio(contentMode: .fill)
                    .privacySensitive()
                    .id(photo.id)
                    .transition(move)
            }
            .clipped()
    }

    private var move: AnyTransition { .push(from: entry.last == .kept ? .leading : .trailing) }

    private func caption(_ photo: SortEntry.Photo, alignment: HorizontalAlignment = .center) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(photo.title).font(.subheadline.weight(.semibold))
            Text(photo.left).font(.footnote.monospacedDigit()).foregroundStyle(.white.opacity(0.6))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func trash(_ photo: SortEntry.Photo, side: CGFloat = 54) -> some View {
        button("trash.fill", DecideIntent(photo.id, keeps: false), side: side).accessibilityLabel("common.delete")
    }

    private func keep(_ photo: SortEntry.Photo, side: CGFloat = 54) -> some View {
        button("checkmark", DecideIntent(photo.id, keeps: true), side: side).accessibilityLabel("library.keep")
    }

    @ViewBuilder private var undo: some View {
        if entry.last != nil { button("arrow.uturn.backward", UndoIntent(), side: 44).accessibilityLabel("home.action.undo") }
    }

    private func button(_ symbol: String, _ intent: some AppIntent, side: CGFloat) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol).font(.system(size: side * 0.38, weight: .semibold))
                .frame(width: side, height: side)
                .background(family == .systemSmall ? .black.opacity(0.55) : .white.opacity(0.17), in: .circle)
        }
        .buttonStyle(.plain)
    }
}
