import Foundation

/// 사람이 보고 고른 사진. 앱 휴지통에는 이것만 담을 수 있고 이 파일 밖에서는 만들 수 없다.
nonisolated struct ReviewedPhoto: Hashable, Sendable {
    let id: String
    fileprivate init(id: String) { self.id = id }
}

/// 어떤 사진이 화면에 그림으로 나왔는지
@MainActor
final class SeenPhotos {
    private var ids: Set<String> = []
    /// 빈칸으로 나온 사진. 스크롤로 지나쳐도 그림이 뜨기 전에는 빠지지 않는다.
    private var blank: Set<String> = []

    func show(_ id: String, hasPicture: Bool) {
        if hasPicture {
            ids.insert(id)
            blank.remove(id)
        } else if !ids.contains(id) {
            blank.insert(id)
        }
    }

    /// 편집했거나 사라진 사진은 다시 봐야 한다.
    func forget(_ id: String) { ids.remove(id) }

    /// 한 장씩 정할 때. 그림을 본 사진만 나온다.
    func photo(_ id: String) -> ReviewedPhoto? { ids.contains(id) ? ReviewedPhoto(id: id) : nil }

    /// 목록에서 직접 고를 때. 아직 나온 적 없는 아래쪽 사진은 전체 선택으로만 고를 수 있어 넣고, 빈칸으로 나온 사진은 뺀다.
    func photos(picked: [String]) -> [ReviewedPhoto] {
        picked.filter { !blank.contains($0) }.map(ReviewedPhoto.init)
    }
}
