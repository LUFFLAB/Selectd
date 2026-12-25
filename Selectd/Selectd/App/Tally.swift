import SwiftUI

/// 사진 수에 단위를 붙이는 유일한 곳. 동영상만 모은 묶음은 「장」이 아니라 「개」로 센다.
struct Tally {
    private let count: Int
    private let isVideo: Bool

    init(_ shots: [Shot]) { self.init(shots.count, of: shots) }

    /// 묶음 가운데 일부만 셀 때. 세는 동안 단위가 바뀌지 않게 묶음 전체를 보고 정한다.
    init(_ count: Int, of shots: [Shot]) {
        self.count = count
        isVideo = !shots.isEmpty && shots.allSatisfy { $0.kind == .video }
    }

    static func groups(_ count: Int) -> String { String(format: String(localized: "home.groupCount"), count) }

    var total: String { String(format: isVideo ? String(localized: "common.videoCount") : String(localized: "common.photoCount"), count) }
    var left: String { String(format: isVideo ? String(localized: "feed.leftVideos") : String(localized: "feed.left"), count) }
    var selected: String { String(format: isVideo ? String(localized: "grid.selectedVideos") : String(localized: "grid.selected"), count) }
}

/// 날짜나 묶음 밑에 적는 사진 수와 동영상 수. 하나도 없는 쪽은 자리를 비우지 않는다.
struct ShotCounts: View {
    let photos: Int
    let videos: Int

    init(_ shots: [Shot]) {
        videos = shots.count { $0.kind == .video }
        photos = shots.count - videos
    }

    var body: some View {
        HStack(spacing: 7) {
            if photos > 0 { count(photos, "photo", String(localized: "photo.item")) }
            if videos > 0 { count(videos, "video", String(localized: "video.item")) }
        }
        .fixedSize()
    }

    private func count(_ number: Int, _ symbol: String, _ name: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).imageScale(.small)
            Text(number, format: .number).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(number.formatted())" as String)
    }
}
