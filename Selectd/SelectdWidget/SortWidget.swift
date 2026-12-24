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

/// 위젯에서 정리할 하루. 메모리가 적은 위젯에서 보관함을 다 읽지 않도록 그날 사진만 찾는다.
struct Deck {
    let day: Date
    let photos: [PHAsset]

    /// 지난해들의 오늘, 최근 날짜 순서. 홈과 같다.
    static func next(_ decisions: DecisionManager, today: Date = .now, calendar: Calendar = .current) -> Deck? {
        guard let oldest = fetch(limit: 1, oldestFirst: true).firstObject?.creationDate else { return nil }
        let years = max(0, calendar.component(.year, from: today) - calendar.component(.year, from: oldest))
        for year in 0..<years {
            let past = calendar.date(byAdding: .year, value: -year - 1, to: today)
            // 2월 29일의 지난해 오늘은 없다.
            guard let past, calendar.component(.day, from: past) == calendar.component(.day, from: today) else { continue }
            if let deck = Deck(past, decisions, calendar) { return deck }
        }
        var recent: Date?
        fetch().enumerateObjects { asset, _, stop in
            guard let date = asset.creationDate, isPending(asset, decisions) else { return }
            recent = date
            stop.pointee = true
        }
        return recent.flatMap { Deck($0, decisions, calendar) }
    }

    private init?(_ date: Date, _ decisions: DecisionManager, _ calendar: Calendar) {
        guard let span = calendar.dateInterval(of: .day, for: date) else { return nil }
        var found: [PHAsset] = []
        Self.fetch(NSPredicate(format: "creationDate >= %@ AND creationDate < %@", span.start as NSDate, span.end as NSDate), oldestFirst: true)
            .enumerateObjects { asset, _, _ in
                if Self.isPending(asset, decisions) { found.append(asset) }
            }
        guard !found.isEmpty else { return nil }
        day = span.start
        photos = found
    }

    /// 홈 화면은 남도 보므로 스크린샷은 띄우지 않는다. 보관함 조건으로 빼면 일반 사진까지 빠진다.
    private static func isPending(_ asset: PHAsset, _ decisions: DecisionManager) -> Bool {
        !asset.mediaSubtypes.contains(.photoScreenshot) && decisions.decision(for: asset.localIdentifier) == nil
    }

    private static func fetch(_ predicate: NSPredicate? = nil, limit: Int = 0, oldestFirst: Bool = false) -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = .typeUserLibrary
        options.predicate = predicate
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: oldestFirst)]
        options.fetchLimit = limit
        return PHAsset.fetchAssets(with: .image, options: options)
    }
}

struct SortEntry: TimelineEntry {
    struct Photo {
        let id: String
        let image: UIImage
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
        // iOS는 위젯 크기에 비해 큰 사진을 거부하고 위젯을 빈칸으로 둔다. 짧은 변의 네 배까지는 어느 기기에서나 받는다.
        let side = min(960, min(size.width, size.height) * 4)
        let access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard access == .authorized || access == .limited, let decisions = DecisionManager.widget() else { return SortEntry(content: .closed) }
        let last = LastTap.id.flatMap { decisions.lastChange?.ids == [$0] ? decisions.decision(for: $0) : nil }
        guard let deck = Deck.next(decisions) else { return SortEntry(content: .done, last: last) }
        // 오프라인이면 iCloud에만 있는 사진은 건너뛴다.
        for asset in deck.photos.prefix(5) {
            guard let image = await picture(of: asset, side: side) else { continue }
            let years = Calendar.current.dateComponents([.year], from: deck.day, to: Calendar.current.startOfDay(for: .now))
            let isToday = Calendar.current.date(byAdding: years, to: deck.day) == Calendar.current.startOfDay(for: .now)
            let title = isToday && years.year ?? 0 > 0 ? yearsAgo(years.year ?? 0) : dayTitle(deck.day)
            return SortEntry(content: .photo(Photo(id: asset.localIdentifier, image: image, title: title, left: Tally(deck.photos.map { Shot($0) }).left)), last: last)
        }
        return SortEntry(content: .closed)
    }

    private static func picture(of asset: PHAsset, side: CGFloat) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { answer in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: options) { image, _ in
                answer.resume(returning: image)
            }
        }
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
        if keeps ? decisions.keep([id]) : decisions.trash([photo]) { LastTap.id = id }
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
        Image(uiImage: photo.image).resizable().widgetAccentedRenderingMode(.fullColor).aspectRatio(contentMode: .fit)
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
                Image(uiImage: photo.image).resizable().widgetAccentedRenderingMode(.fullColor).aspectRatio(contentMode: .fill)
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
