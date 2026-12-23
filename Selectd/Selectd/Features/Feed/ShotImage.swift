import Photos
import SwiftUI

struct ShotImage: View {
    let id: String
    let size: PhotoLibraryService.ImageSize
    var fill = false
    @Environment(PhotoLibraryService.self) private var photos
    @State private var loaded: (id: String, image: UIImage)?
    /// 원하는 크기를 받기 전에 보여 주는 작은 사진
    @State private var rough: (id: String, image: UIImage)?
    @State private var missing = false
    @State private var request: PHImageRequestID?
    /// 요청할 때마다 는다. 앞선 요청의 늦은 답이 새 사진을 멈추지 않게 한다.
    @State private var turn = 0

    var body: some View {
        Color.clear
            .overlay {
                let cached = photos.cached(id, size)
                let sharp = loaded.flatMap { $0.id == id ? $0.image : nil } ?? cached.flatMap { $0.exact ? $0.image : nil }
                let soft = rough.flatMap { $0.id == id ? $0.image : nil } ?? cached?.image
                if photos.assets[id] != nil, sharp != nil || soft != nil {
                    // 늦게 받은 사진은 흐린 사진 위에서 서서히 선명해진다. 갑자기 바뀌면 어지럽다.
                    ZStack {
                        if let soft { picture(soft).interpolation(.high).modifier(Fill(fill: fill)) }
                        if let sharp { picture(sharp).modifier(Fill(fill: fill)).transition(.opacity) }
                    }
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
            .onChange(of: photos.assets[id]?.modificationDate) {
                // 사진 앱에서 편집했으면 편집 전 사진을 보고 정하지 않게 한다.
                loaded = nil
                rough = nil
                load()
            }
            // 메뉴를 옮기면 화면이 잠깐 사라지며 요청이 멈춘다. 돌아오면 다시 받는다.
            .onAppear { if request == nil, loaded?.id != id { load() } }
            .onDisappear(perform: cancel)
            .accessibilityHidden(true)
    }

    private func picture(_ image: UIImage) -> Image { Image(uiImage: image).resizable() }

    private struct Fill: ViewModifier {
        let fill: Bool
        func body(content: Content) -> some View { content.aspectRatio(contentMode: fill ? .fill : .fit) }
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
        turn += 1
        let mine = turn
        request = photos.request(id, size) { image, final in
            guard mine == turn else { return }
            if let image {
                if !final {
                    rough = (wanted, image)
                } else if rough?.id == wanted || photos.cached(wanted, size) != nil {
                    withAnimation(.easeInOut(duration: 0.3)) { loaded = (wanted, image) }
                } else {
                    loaded = (wanted, image)
                }
                photos.markSeen(wanted, size)
            }
            guard final, image == nil else { return }
            missing = loaded?.id != wanted && rough?.id != wanted
            // iCloud에서 받다가 끊기면 흐린 채로 두지 않고 다시 받는다.
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if request != nil, mine == turn { load() }
            }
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
