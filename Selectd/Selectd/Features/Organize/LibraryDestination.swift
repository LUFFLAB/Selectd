import Photos

enum LibraryDestination: Identifiable {
    case photos(ReviewSession)
    case videos(ReviewBatch)
    case preview(PhotoItem)

    var id: String {
        switch self {
        case .photos(let session): session.id.uuidString
        case .videos(let batch): batch.id.uuidString
        case .preview(let item): item.id
        }
    }

    init(opening asset: PHAsset, in visible: [PHAsset], scope: PhotoGrid.Scope,
         decisions: [String: PhotoDecision], title: String) {
        let pending: PhotoDecision = scope == .later ? .later : .undecided
        let media = asset.mediaType
        let id = asset.localIdentifier
        guard media == .image || media == .video,
              decisions[id, default: .undecided] == pending,
              let start = visible.firstIndex(where: { $0.localIdentifier == id })
        else {
            self = .preview(PhotoItem(asset: asset))
            return
        }

        func eligible(_ candidate: PHAsset) -> Bool {
            candidate.mediaType == media && decisions[candidate.localIdentifier, default: .undecided] == pending
        }

        var ordered = visible[start...].filter(eligible)
        ordered.append(contentsOf: visible[..<start].lazy.filter(eligible))
        if media == .video {
            self = .videos(ReviewBatch(assets: ordered, title: title))
        } else {
            self = .photos(ReviewSession(photos: ordered, title: title))
        }
    }
}
