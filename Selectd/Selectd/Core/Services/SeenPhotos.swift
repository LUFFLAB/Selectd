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
    /// 화면에 자리는 있는데 아직 그림이 없는 사진
    private var blank: [UUID: String] = [:]

    func show(_ id: String, in view: UUID, hasPicture: Bool) {
        blank[view] = hasPicture ? nil : id
        if hasPicture { ids.insert(id) }
    }

    func leave(_ view: UUID) { blank[view] = nil }

    /// 편집했거나 사라진 사진은 다시 봐야 한다.
    func forget(_ id: String) { ids.remove(id) }

    /// 한 장씩 정할 때. 그림을 본 사진만 나온다.
    func photo(_ id: String) -> ReviewedPhoto? { ids.contains(id) ? ReviewedPhoto(id: id) : nil }

    /// 목록에서 직접 고를 때. 아래쪽까지 전체 선택한 사진은 넣고, 빈칸으로 보이는 사진은 뺀다.
    func photos(picked: [String]) -> [ReviewedPhoto] {
        let hidden = Set(blank.values).subtracting(ids)
        return picked.filter { !hidden.contains($0) }.map(ReviewedPhoto.init)
    }
}
