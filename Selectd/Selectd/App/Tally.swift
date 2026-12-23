import Foundation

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

    var total: String { String(format: isVideo ? String(localized: "common.videoCount") : String(localized: "common.photoCount"), count) }
    var left: String { String(format: isVideo ? String(localized: "feed.leftVideos") : String(localized: "feed.left"), count) }
    var selected: String { String(format: isVideo ? String(localized: "grid.selectedVideos") : String(localized: "grid.selected"), count) }
}
