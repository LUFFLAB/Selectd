import CoreGraphics
import Foundation
import Photos
import UIKit

nonisolated struct SimilarPhotoGroup: Identifiable, Sendable, Equatable, Codable {
    let ids: [String]
    let suggestedID: String
    var id: String { ids[0] }

    func keeping(_ chosen: String, favorites: Set<String>) -> [String: PhotoDecision] {
        guard ids.contains(chosen), ids.count > 1 else { return [:] }
        var changes = [String: PhotoDecision]()
        for id in ids {
            changes[id] = id == chosen || favorites.contains(id) ? .kept : .trashed
        }
        return changes
    }
}

nonisolated struct SimilarPhotoSample {
    static let window: TimeInterval = 30
    private static let side = 24
    private let id: String
    private let date: Date
    private let isFavorite: Bool
    private let orientation: Int
    private let aspectRatio: Double
    private let pixels: [UInt8]
    private let contrast: Int
    private let detail: Int
    private var recommendationRank: (Int, Int) { (isFavorite ? 1 : 0, detail) }

    static func nearbyIndices(in dates: [Date]) -> [Int] {
        var indices = IndexSet()
        for i in dates.indices.dropFirst() where dates[i - 1].timeIntervalSince(dates[i]) <= window {
            indices.insert(i - 1)
            indices.insert(i)
        }
        return Array(indices.prefix(500))
    }

    private static func downsample(_ image: CGImage) -> [UInt8]? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }

        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return nil }
        return withExtendedLifetime(context) {
            Array(UnsafeRawBufferPointer(start: data, count: side * side * 4))
        }
    }

    init?(id: String, date: Date, isFavorite: Bool, image: CGImage, orientation: Int) {
        guard let pixels = Self.downsample(image) else { return nil }
        let side = Self.side
        let count = side * side
        var luminance = [Int]()
        luminance.reserveCapacity(count)
        var sum = 0
        var squares = 0
        var detail = 0
        for i in 0 ..< count {
            let offset = i * 4
            let value = (Int(pixels[offset]) + 2 * Int(pixels[offset + 1]) + Int(pixels[offset + 2])) / 4
            luminance.append(value)
            sum += value
            squares += value * value
            if i % side > 0 {
                let dx = value - luminance[i - 1]
                detail += dx * dx
            }
            if i >= side {
                let dy = value - luminance[i - side]
                detail += dy * dy
            }
        }

        self.id = id
        self.date = date
        self.isFavorite = isFavorite
        self.orientation = orientation
        aspectRatio = Double(image.width) / Double(image.height)
        self.pixels = pixels
        contrast = squares - sum * sum / count
        self.detail = detail
    }

    private func matches(_ other: Self) -> Bool {
        guard orientation == other.orientation,
              abs(aspectRatio - other.aspectRatio) <= 0.05 * aspectRatio else { return false }

        let count = Self.side * Self.side
        let maxSquaredError = count * 24 * 24
        let lowContrastBound = count * 6 * 6 + min(contrast, other.contrast) / 2
        let limit = 3 * min(maxSquaredError, lowContrastBound)
        var error = 0
        for i in pixels.indices {
            let delta = Int(pixels[i]) - Int(other.pixels[i])
            error += delta * delta
            if error > limit { return false }
        }
        return true
    }

    static func groups(in photos: [Self]) -> [SimilarPhotoGroup] {
        var groups: [SimilarPhotoGroup] = []
        var assigned = Set<String>()
        for (index, first) in photos.enumerated() {
            guard !Task.isCancelled else { return [] }
            guard assigned.insert(first.id).inserted else { continue }
            var matches = [first]
            for photo in photos[(index + 1)...] {
                guard first.date.timeIntervalSince(photo.date) <= window else { break }
                guard !assigned.contains(photo.id), first.matches(photo) else { continue }
                assigned.insert(photo.id)
                matches.append(photo)
            }
            guard matches.count > 1 else { continue }
            for range in Moment.sections(for: matches.count) {
                let part = matches[range]
                guard let best = part.max(by: { $0.recommendationRank < $1.recommendationRank }) else { continue }
                groups.append(SimilarPhotoGroup(ids: part.map(\.id), suggestedID: best.id))
            }
        }
        return groups
    }
}

actor SimilarPhotoScanner {
    func scan(_ assets: [PHAsset]) async -> [SimilarPhotoGroup] {
        guard !Task.isCancelled else { return [] }
        let shots = assets.prefix(3_000).compactMap { asset -> (asset: PHAsset, date: Date)? in
            guard asset.mediaType == .image, let date = asset.creationDate else { return nil }
            return (asset, date)
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        var samples: [SimilarPhotoSample] = []
        for index in SimilarPhotoSample.nearbyIndices(in: shots.map(\.date)) {
            guard !Task.isCancelled else { return [] }
            let (asset, date) = shots[index]
            guard let thumbnail = await thumbnail(for: asset, options: options), !Task.isCancelled,
                  let image = thumbnail.cgImage,
                  let sample = SimilarPhotoSample(
                    id: asset.localIdentifier, date: date, isFavorite: asset.isFavorite,
                    image: image, orientation: thumbnail.imageOrientation.rawValue
                  ) else { continue }
            samples.append(sample)
        }
        return SimilarPhotoSample.groups(in: samples)
    }

    private func thumbnail(for asset: PHAsset, options: PHImageRequestOptions) async -> UIImage? {
        let manager = PHImageManager.default()
        let (stream, result) = AsyncStream<UIImage>.makeStream()
        let requestID = manager.requestImage(
            for: asset, targetSize: CGSize(width: 96, height: 96), contentMode: .aspectFit, options: options
        ) { @Sendable image, _ in
            if let image { result.yield(image) }
            result.finish()
        }
        result.onTermination = { reason in
            if case .cancelled = reason { manager.cancelImageRequest(requestID) }
        }
        var iterator = stream.makeAsyncIterator()
        return await iterator.next()
    }
}
