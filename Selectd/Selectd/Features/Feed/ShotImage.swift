import Photos
import SwiftUI

struct ShotImage: View {
    let id: String
    let size: PhotoLibraryService.ImageSize
    var fill = false
    @Environment(PhotoLibraryService.self) private var photos
    @State private var loaded: (id: String, image: UIImage)?
    @State private var missing = false
    @State private var request: PHImageRequestID?

    var body: some View {
        Color.clear
            .overlay {
                if photos.assets[id] != nil, let image = loaded.flatMap({ $0.id == id ? $0.image : nil }) ?? photos.cached(id, size)?.image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                } else {
                    Rectangle().fill(.gray.opacity(0.16))
                        .overlay {
                            if missing { Image(systemName: "icloud.slash").foregroundStyle(.secondary) }
                        }
                }
            }
            .clipped()
            .onChange(of: id, initial: true) { load() }
            .onChange(of: photos.loads) { if missing { load() } }
            .onChange(of: photos.assets[id]?.modificationDate) { load() }
            .onDisappear(perform: cancel)
            .accessibilityHidden(true)
    }

    private func cancel() {
        if let request { photos.cancel(request) }
        request = nil
    }

    private func load() {
        cancel()
        missing = false
        if let cached = photos.cached(id, size), cached.exact {
            loaded = (id, cached.image)
            photos.markSeen(id, size)
            return
        }
        let wanted = id
        request = photos.request(id, size) { image, final in
            guard wanted == id else { return }
            if let image {
                loaded = (wanted, image)
                photos.markSeen(wanted, size)
            }
            if final { missing = image == nil && loaded?.id != wanted }
        }
    }
}

extension Shot {
    /// 원본 비율 그대로 들어가는 자리. 사진을 잘라 보여 주지 않는다.
    func rect(in size: CGSize) -> CGRect {
        let ratio = CGFloat(max(0.05, min(20, aspect)))
        let width = min(size.width, size.height * ratio)
        let height = width / ratio
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }
}
