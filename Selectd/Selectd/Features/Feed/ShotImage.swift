import Photos
import SwiftUI

struct ShotImage: View {
    let id: String
    let size: PhotoLibraryService.ImageSize
    var fill = false
    /// 앞 사진 뒤에 미리 그려 둘 때는 false. 가려진 사진은 본 것으로 치지 않는다.
    var isShown = true
    @Environment(\.isCovered) private var isCovered
    @Environment(PhotoLibraryService.self) private var photos
    @State private var loaded: (key: Key, image: UIImage)?
    /// 원하는 크기를 받기 전에 보여 주는 작은 사진
    @State private var rough: (key: Key, image: UIImage)?
    @State private var missing = false

    /// 사진 앱에서 편집하면 달라져, 편집 전 사진을 보고 정하지 않게 한다.
    private struct Key: Equatable {
        let id: String
        let edited: Date?
        let exists: Bool
    }

    var body: some View {
        let asset = photos.assets[id]
        let key = Key(id: id, edited: asset?.modificationDate, exists: asset != nil)
        let cached = photos.cached(id, size)
        let sharp = loaded.flatMap { $0.key == key ? $0.image : nil } ?? cached.flatMap { $0.exact ? $0.image : nil }
        let soft = rough.flatMap { $0.key == key ? $0.image : nil } ?? cached?.image
        let hasPicture = key.exists && (sharp != nil || soft != nil)
        Color.clear
            .overlay {
                if hasPicture {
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
            // 화면에서 사라지면 멈추고 돌아오면 다시 시작하는 일을 SwiftUI에 맡긴다. 요청을 따로 들고 있지 않는다.
            .task(id: key) { await load(key) }
            .onAppear { report(hasPicture) }
            .onChange(of: Look(id: id, isShown: isShown && !isCovered, hasPicture: hasPicture)) { _, look in report(look.hasPicture) }
            .accessibilityHidden(true)
    }

    private struct Look: Equatable {
        let id: String
        let isShown: Bool
        let hasPicture: Bool
    }

    /// 알아보기 어려운 작은 그림과 가려진 그림은 알리지 않는다.
    private func report(_ hasPicture: Bool) {
        if isShown, !isCovered, size != .strip { photos.seen.show(id, hasPicture: hasPicture) }
    }

    private func picture(_ image: UIImage) -> Image { Image(uiImage: image).resizable() }

    private struct Fill: ViewModifier {
        let fill: Bool
        func body(content: Content) -> some View { content.aspectRatio(contentMode: fill ? .fill : .fit) }
    }

    /// 선명한 사진을 받을 때까지 끝나지 않는다. iCloud에서 받다가 끊기면 잠시 뒤 다시 받는다.
    private func load(_ key: Key) async {
        guard loaded?.key != key else { return }
        missing = !key.exists
        let wasSoft = photos.cached(id, size) != nil
        while key.exists, !Task.isCancelled {
            if let cached = photos.cached(id, size), cached.exact {
                loaded = (key, cached.image)
                return
            }
            for await (image, final) in photos.images(id, size) {
                guard final else {
                    rough = (key, image)
                    continue
                }
                withAnimation(wasSoft || rough?.key == key ? .easeInOut(duration: 0.3) : nil) { loaded = (key, image) }
                missing = false
                return
            }
            guard !Task.isCancelled else { return }
            missing = rough?.key != key
            try? await Task.sleep(for: .seconds(1.5))
        }
    }
}

extension EnvironmentValues {
    /// 정리 화면이 덮고 있는 홈과 달력. 그 아래에서 뜬 사진은 본 것으로 치지 않는다.
    @Entry var isCovered = false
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
