import CoreGraphics
import Foundation
import Photos
import UIKit
import Vision

/// 짧은 사이에 거의 같은 장면을 찍은 사진
nonisolated struct LookAlikes: Identifiable, Equatable, Sendable, Codable {
    let ids: [String]
    var id: String { ids[0] }
}

/// 사진에 담긴 장면을 견준다. 기기 안에서만 하고 밖으로 아무것도 보내지 않는다.
nonisolated enum Likeness {
    /// 이만큼 떨어져 찍은 사진까지 견준다.
    static let window: TimeInterval = 600
    /// 사이에 다른 사진이 끼어 있어도 이만큼 앞까지 본다.
    static let reach = 12
    /// 실제 보관함에서 서로 상관없는 사진은 98%가 0.8보다 멀었다. 몇 초 안에 찍은 사진은 구도가 달라도 같은 장면일 때가 많아 조금 더 너그럽게 본다.
    static func limit(_ gap: TimeInterval) -> Float { gap <= 5 ? 0.68 : 0.58 }

    /// 촬영 순서대로 받는다. 첫 사진 하나가 아니라 묶음 안의 어느 사진과든 닮았으면 함께 묶어, 조금씩 움직이며 찍은 열 장이 두 장씩 쪼개지지 않는다.
    static func groups(_ dates: [Date], alike: (Int, Int) -> Bool) -> [[Int]] {
        var parent = Array(dates.indices)
        func root(_ index: Int) -> Int {
            var index = index
            while parent[index] != index { index = parent[index] }
            return index
        }
        for index in dates.indices {
            for other in (max(0, index - reach)..<index).reversed() {
                guard dates[index].timeIntervalSince(dates[other]) <= window else { break }
                let (a, b) = (root(index), root(other))
                if a != b, alike(index, other) { parent[max(a, b)] = min(a, b) }
            }
        }
        return Dictionary(grouping: dates.indices, by: root).values.filter { $0.count > 1 }.sorted { $0[0] < $1[0] }
    }

    static func print(of image: CGImage) -> VNFeaturePrintObservation? {
        // 시뮬레이터는 이 계산을 하지 못해 비슷한 사진을 찾지 않는다.
        let request = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first
    }

    static func alike(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation, gap: TimeInterval) -> Bool {
        var distance: Float = 0
        return (try? a.computeDistance(&distance, to: b)) != nil && distance <= limit(gap)
    }
}

/// 닮은 사진과 동영상 용량. 한 번 살핀 날과 동영상은 다시 살피지 않는다.
actor PhotoSurvey {
    nonisolated struct Notes: Codable, Sendable {
        struct Day: Codable, Sendable {
            let signature: String
            let groups: [LookAlikes]
        }

        struct Size: Codable, Sendable {
            let bytes: Int64
            let modified: Date?
        }

        var days: [String: Day] = [:]
        var sizes: [String: Size] = [:]
    }

    private let url: URL
    private var notes: Notes?

    init(url: URL = .cachesDirectory.appending(path: "survey.json")) { self.url = url }

    private func read() -> Notes {
        if let notes { return notes }
        let saved = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Notes.self, from: $0) } ?? Notes()
        notes = saved
        return saved
    }

    /// 지워도 다시 만들 수 있는 기록이라 쓰지 못해도 그대로 둔다.
    private func save() {
        guard let notes, let data = try? JSONEncoder().encode(notes) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func sizes(of assets: [String: PHAsset]) -> [String: Int64] {
        read().sizes.filter { id, size in assets[id].map { $0.modificationDate == size.modified } ?? false }.mapValues(\.bytes)
    }

    /// 아직 모르는 동영상의 용량을 잰다. 새로 알게 된 것이 있으면 true
    func measure(_ assets: [String: PHAsset]) -> Bool {
        let known = sizes(of: assets)
        var found = read()
        found.sizes = found.sizes.filter { known[$0.key] != nil }
        var changed = false
        for (id, asset) in assets where asset.mediaType == .video && known[id] == nil {
            if Task.isCancelled { break }
            guard let bytes = Self.bytes(of: asset) else { continue }
            found.sizes[id] = .init(bytes: bytes, modified: asset.modificationDate)
            changed = true
        }
        notes = found
        if changed { save() }
        return changed
    }

    private static func bytes(of asset: PHAsset) -> Int64? {
        let sizes = PHAssetResource.assetResources(for: asset).compactMap { resource -> Int64? in
            if #available(iOS 27, *) { return resource.dataSize.map(Int64.init) }
            // iOS 26에는 공개된 속성이 없어 값이 있을 때만 쓴다.
            return resource.responds(to: Selector(("fileSize"))) ? (resource.value(forKey: "fileSize") as? NSNumber)?.int64Value : nil
        }
        return sizes.isEmpty ? nil : sizes.reduce(0, +)
    }

    /// 최근 날짜부터 살피며 찾을 때마다 알린다. 아직 살피지 못한 날은 지난번 결과를 그대로 둔다.
    func lookAlikes(in rolls: [Roll], assets: [String: PHAsset], found: @MainActor ([LookAlikes]) -> Void) async {
        var known = read().days
        var fresh = 0
        func publish() async {
            let present = Set(rolls.map(\.id))
            known = known.filter { present.contains($0.key) }
            if fresh > 0 {
                notes?.days = known
                save()
            }
            await found(rolls.flatMap { known[$0.id]?.groups ?? [] })
        }
        await publish()
        for roll in rolls {
            let shots = Self.close(roll.shots)
            let signature = Self.signature(shots, assets: assets)
            // 기기에 작은 사진조차 없던 날은 다음에 다시 살핀다.
            guard known[roll.id]?.signature != signature else { continue }
            var prints: [(shot: Shot, date: Date, print: VNFeaturePrintObservation)] = []
            var missing = false
            for shot in shots {
                guard let date = shot.date, let asset = assets[shot.id] else { continue }
                let image = await Self.thumbnail(asset)
                guard !Task.isCancelled else { return }
                if image == nil { missing = true }
                if let print = image.flatMap(Likeness.print) { prints.append((shot, date, print)) }
            }
            let groups = Likeness.groups(prints.map(\.date)) { Likeness.alike(prints[$0].print, prints[$1].print, gap: abs(prints[$0].date.timeIntervalSince(prints[$1].date))) }
            known[roll.id] = .init(signature: missing ? "" : signature, groups: groups.map { group in LookAlikes(ids: group.map { prints[$0].shot.id }) })
            fresh += 1
            if fresh % 15 == 0 { await publish() }
            guard !Task.isCancelled else { return }
        }
        await publish()
    }

    /// 사진이 늘거나 줄거나 편집되면 그날을 다시 살핀다.
    private static func signature(_ shots: [Shot], assets: [String: PHAsset]) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for shot in shots {
            for byte in "\(shot.id)\(assets[shot.id]?.modificationDate?.timeIntervalSince1970 ?? 0)".utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        }
        return "2-\(shots.count)-\(hash)"
    }

    /// 앞뒤로 이어 찍은 사진만 견준다.
    static func close(_ shots: [Shot]) -> [Shot] {
        let photos = shots.filter { $0.kind == .photo && $0.date != nil }
        return photos.indices.filter { index in
            [index - 1, index + 1].contains { other in
                photos.indices.contains(other)
                    && abs(photos[other].date!.timeIntervalSince(photos[index].date!)) <= Likeness.window
            }
        }.map { photos[$0] }
    }

    private static func thumbnail(_ asset: PHAsset) async -> CGImage? {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 96, height: 96), contentMode: .aspectFit,
                                                  options: options) { @Sendable image, _ in
                continuation.resume(returning: image?.cgImage)
            }
        }
    }
}
