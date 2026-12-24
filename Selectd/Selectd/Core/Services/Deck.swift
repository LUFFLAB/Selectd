import Photos
import UIKit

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

/// 위젯에 그릴 사진. iOS는 위젯 크기에 비해 큰 사진을 거부하고 위젯을 빈칸으로 두므로, 크기를 맞춰 받은 것만 이 파일에서 만든다.
struct WidgetPicture {
    let image: UIImage

    private init(image: UIImage) { self.image = image }

    static func fetch(_ asset: PHAsset, for size: CGSize) async -> WidgetPicture? {
        // 짧은 변의 네 배까지는 어느 기기에서나 받는다.
        let side = min(960, min(size.width, size.height) * 4)
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = true
        let image = await withCheckedContinuation { answer in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: options) { image, _ in
                answer.resume(returning: image)
            }
        }
        return image.map(WidgetPicture.init)
    }
}
