import Photos
import Synchronization

nonisolated struct AlbumAddition: Sendable, Equatable {
    let assetIDsByAlbumID: [String: [String]]

    var albumCount: Int { assetIDsByAlbumID.count }

    init(assetIDs: [String], existingIDsByAlbumID: [String: Set<String>]) {
        var seen = Set<String>()
        let selected = assetIDs.filter { seen.insert($0).inserted }
        assetIDsByAlbumID = existingIDsByAlbumID.compactMapValues { existing in
            let added = selected.filter { !existing.contains($0) }
            return added.isEmpty ? nil : added
        }
    }
}

nonisolated struct AlbumDestination: Identifiable, Sendable {
    enum ID: Hashable {
        case existing(String)
        case draft(UUID)
    }

    let id: ID
    let title: String
    let cover: PHAsset?
    let count: Int
    let includedCount: Int

    var isDraft: Bool {
        if case .draft = id { return true }
        return false
    }
}

extension PhotoLibraryService {
    @concurrent
    func albumDestinations(for assets: [PHAsset]) async throws -> [AlbumDestination] {
        guard !assets.isEmpty else { return [] }
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        let options = membershipOptions(for: assets.map(\.localIdentifier))
        var destinations = [AlbumDestination]()
        for index in 0..<albums.count {
            try Task.checkCancellation()
            let album = albums[index]
            guard album.isWritablePersonalAlbum else { continue }
            let contents = PHAsset.fetchAssets(in: album, options: nil)
            let members = PHAsset.fetchAssets(in: album, options: options)
            destinations.append(AlbumDestination(
                id: .existing(album.localIdentifier),
                title: album.localizedTitle ?? String(localized: "album.defaultName"),
                cover: contents.lastObject,
                count: contents.count,
                includedCount: members.count
            ))
        }
        return destinations
    }

    @concurrent
    func add(_ assets: [PHAsset], to destinations: [AlbumDestination]) async throws -> AlbumAddition {
        let ids = assets.map(\.localIdentifier)
        guard !ids.isEmpty, !destinations.isEmpty else { throw AlbumEditError.unavailable }
        let current = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        guard current.count == Set(ids).count else { throw AlbumEditError.unavailable }
        let assetsByID = Dictionary(uniqueKeysWithValues: (0..<current.count).map { index in
            let asset = current[index]
            return (asset.localIdentifier, asset)
        })

        var titles = [String]()
        var albumIDs = [String]()
        for destination in destinations {
            switch destination.id {
            case .existing(let id): albumIDs.append(id)
            case .draft: titles.append(destination.title)
            }
        }

        let albums = try writableAlbums(with: albumIDs)
        let options = membershipOptions(for: ids)
        let existing = albums.mapValues { album in
            let contents = PHAsset.fetchAssets(in: album, options: options)
            return Set((0..<contents.count).map { contents[$0].localIdentifier })
        }

        let addition = try await editAlbums(albums) { [titles] requests in
            var requests = requests
            var memberships = existing
            for title in titles {
                let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
                let id = request.placeholderForCreatedAssetCollection.localIdentifier
                requests[id] = request
                memberships[id] = []
            }

            let receipt = AlbumAddition(assetIDs: ids, existingIDsByAlbumID: memberships)
            for (id, request) in requests {
                guard let added = receipt.assetIDsByAlbumID[id] else { continue }
                request.addAssets(added.compactMap { assetsByID[$0] } as NSArray)
            }
            return receipt
        }
        guard addition.albumCount > 0 else { throw AlbumEditError.alreadyAdded }
        return addition
    }

    @concurrent
    func undo(_ addition: AlbumAddition) async throws {
        let albums = try writableAlbums(with: Array(addition.assetIDsByAlbumID.keys))
        let removals = albums.mapValues { album in
            let ids = addition.assetIDsByAlbumID[album.localIdentifier] ?? []
            return PHAsset.fetchAssets(in: album, options: membershipOptions(for: ids))
        }
        try await editAlbums(albums) { requests in
            for (id, request) in requests {
                guard let contents = removals[id], contents.count > 0 else { continue }
                request.removeAssets(contents)
            }
        }
    }
}

private extension PHAssetCollection {
    nonisolated var isWritablePersonalAlbum: Bool {
        assetCollectionType == .album && assetCollectionSubtype == .albumRegular
            && canPerform(.addContent) && canPerform(.removeContent)
    }
}

private nonisolated func membershipOptions(for ids: [String]) -> PHFetchOptions {
    let options = PHFetchOptions()
    options.predicate = NSPredicate(format: "localIdentifier IN %@", ids)
    options.includeAllBurstAssets = true
    options.includeHiddenAssets = true
    return options
}

private nonisolated func writableAlbums(with ids: [String]) throws -> [String: PHAssetCollection] {
    guard !ids.isEmpty else { return [:] }
    let albums = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: ids, options: nil)
    guard albums.count == ids.count else { throw AlbumEditError.unavailable }
    var result = [String: PHAssetCollection]()
    for index in 0..<albums.count {
        let album = albums[index]
        guard album.isWritablePersonalAlbum else { throw AlbumEditError.unavailable }
        result[album.localIdentifier] = album
    }
    return result
}

private nonisolated func editAlbums<Result: Sendable>(
    _ albums: [String: PHAssetCollection],
    changes: @escaping @Sendable ([String: PHAssetCollectionChangeRequest]) -> Result
) async throws -> Result {
    try Task.checkCancellation()
    let result = Mutex<Result?>(nil)
    try await PHPhotoLibrary.shared().performChanges {
        let requests = albums.compactMapValues { PHAssetCollectionChangeRequest(for: $0) }
        guard requests.count == albums.count else { return }
        let value = changes(requests)
        result.withLock { $0 = value }
    }
    guard let value = result.withLock({ $0 }) else { throw AlbumEditError.unavailable }
    return value
}

private nonisolated enum AlbumEditError: LocalizedError {
    case unavailable
    case alreadyAdded

    var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "picker.error.unavailable", table: "AlbumPicker")
        case .alreadyAdded: String(localized: "picker.error.alreadyAdded", table: "AlbumPicker")
        }
    }
}
