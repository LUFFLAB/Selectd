@testable import PhotoCleaner
import CoreGraphics
import Foundation
import Testing

@Suite("유사 사진 찾기")
struct SimilarPhotoScannerTests {
    @Test("선택한 사진과 즐겨찾기는 남기고 같은 묶음 안의 사진만 정리한다")
    func keepFocusedShot() {
        let group = SimilarPhotoGroup(ids: ["a", "b", "c"], suggestedID: "a")
        #expect(group.keeping("b", favorites: []) == ["a": .trashed, "b": .kept, "c": .trashed])
        #expect(group.keeping("b", favorites: ["a", "other"]) == ["a": .kept, "b": .kept, "c": .trashed])
        #expect(group.keeping("a", favorites: ["b", "c"]).values.allSatisfy { $0 == .kept })
        #expect(group.keeping("other", favorites: []).isEmpty)
    }

    @MainActor
    @Test("필름을 훑을 때 화면 밖으로 나가도 첫 사진과 마지막 사진에서 멈춘다")
    func shotStripEdges() {
        #expect(SimilarShots.index(at: -1, width: 240, count: 5) == 0)
        #expect(SimilarShots.index(at: 48, width: 240, count: 5) == 1)
        #expect(SimilarShots.index(at: 320, width: 240, count: 5) == 4)
        #expect(SimilarShots.index(at: 19, width: 0, count: 5) == 0)
    }

    @Test("촬영 시각이 가까운 사진만 최신순으로 골라 썸네일 요청 수를 제한한다")
    func nearbyShotsOnly() {
        let dates = [0, 60, 90, 150, 250, 251].map { Date(timeIntervalSince1970: -Double($0)) }
        #expect(SimilarPhotoSample.nearbyIndices(in: dates) == [1, 2, 4, 5])
        let burst = Array(repeating: Date(timeIntervalSince1970: 0), count: 600)
        #expect(SimilarPhotoSample.nearbyIndices(in: burst) == Array(0 ..< 500))
    }

    @Test("다른 장면이 사이에 있어도 같은 구도끼리만 묶고 중복 ID를 제외한다")
    func separatedScenes() throws {
        let shots = try [
            sample("a"), sample("b", .reversed), sample("c"),
            sample("a"), sample("d", .reversed), sample("e", .tinted)
        ]
        #expect(SimilarPhotoSample.groups(in: shots) == [
            SimilarPhotoGroup(ids: ["a", "c"], suggestedID: "a"),
            SimilarPhotoGroup(ids: ["b", "d"], suggestedID: "b")
        ])
    }

    @Test("명암 대비가 없는 사진은 밝기가 조금만 달라도 섞지 않는다")
    func lowContrast() throws {
        let shots = try [sample("a", .flat), sample("b", .flat, exposure: 0.05), sample("c", .flat)]
        #expect(SimilarPhotoSample.groups(in: shots) == [
            SimilarPhotoGroup(ids: ["a", "c"], suggestedID: "a")
        ])
    }

    @Test("비슷한 사진 200장도 빠진 사진 없이 작은 묶음마다 추천한다")
    func largeBurst() throws {
        let photos = try (0..<200).map { try sample(String($0), favorite: $0 == 199) }
        let batches = SimilarPhotoSample.groups(in: photos)
        #expect(batches.count == 17)
        #expect(batches.allSatisfy { (2...12).contains($0.ids.count) && $0.ids.contains($0.suggestedID) })
        #expect(batches.flatMap(\.ids) == (0..<200).map(String.init))
        #expect(batches.last?.suggestedID == "199")
    }

    @Test("취소한 작업은 일부 묶음도 반환하지 않는다")
    func cancellation() async throws {
        let shots = try [sample("a"), sample("b")]
        let result = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return SimilarPhotoSample.groups(in: shots)
        }.value
        #expect(result.isEmpty)
    }

    @Test("초점이 선명한 사진을 추천하고 즐겨찾기를 더 우선한다")
    func suggestion() throws {
        let soft = try sample("soft", .soft)
        let sharp = try sample("sharp")
        let favorite = try sample("favorite", .soft, favorite: true)
        #expect(SimilarPhotoSample.groups(in: [soft, sharp]) == [
            SimilarPhotoGroup(ids: ["soft", "sharp"], suggestedID: "sharp")
        ])
        #expect(SimilarPhotoSample.groups(in: [soft, favorite, sharp]) == [
            SimilarPhotoGroup(ids: ["soft", "favorite", "sharp"], suggestedID: "favorite")
        ])
    }

    @Test("추천 사진이 바뀌어도 첫 사진과 다른 장면까지 연쇄적으로 묶지 않는다")
    func fixedReferenceImage() throws {
        let shots = try [
            sample("first"), sample("favorite", exposure: 0.06, favorite: true),
            sample("different", exposure: 0.12)
        ]
        #expect(SimilarPhotoSample.groups(in: shots) == [
            SimilarPhotoGroup(ids: ["first", "favorite"], suggestedID: "favorite")
        ])
    }

    @Test("첫 촬영 시각에서 벗어난 같은 장면은 별도의 묶음으로 둔다")
    func fixedTimeWindow() throws {
        let shots = try [
            sample("a"), sample("b", age: 20), sample("c", age: 40), sample("d", age: 45)
        ]
        #expect(SimilarPhotoSample.groups(in: shots) == [
            SimilarPhotoGroup(ids: ["a", "b"], suggestedID: "a"),
            SimilarPhotoGroup(ids: ["c", "d"], suggestedID: "c")
        ])
    }

    private enum Scene { case sharp, soft, reversed, tinted, flat }

    private func sample(
        _ id: String, _ scene: Scene = .sharp, age: TimeInterval = 0,
        exposure: CGFloat = 0, favorite: Bool = false
    ) throws -> SimilarPhotoSample {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 96 * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        func stripe(x: Int, width: Int, level: CGFloat) {
            let value = level + exposure
            let tint: CGFloat = scene == .tinted ? 0.2 : 0
            context.setFillColor(red: value + tint, green: value, blue: value - tint, alpha: 1)
            context.fill(CGRect(x: x, y: 0, width: width, height: 96))
        }
        stripe(x: 0, width: 48, level: scene == .reversed ? 0.75 : 0.25)
        stripe(x: 48, width: 48, level: scene == .reversed ? 0.25 : 0.75)
        if scene == .soft { stripe(x: 44, width: 8, level: 0.5) }
        if scene == .flat { stripe(x: 0, width: 96, level: 0.5) }
        let image = try #require(context.makeImage())
        return try #require(SimilarPhotoSample(
            id: id, date: Date(timeIntervalSince1970: -age), isFavorite: favorite, image: image, orientation: 0
        ))
    }
}
