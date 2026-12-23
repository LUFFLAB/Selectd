import Photos
import SwiftUI

struct PhotoCardView: View {
    let photoItem: PhotoItem
    let fit: Bool
    let fold: CGFloat
    let tileSide: CGFloat
    let onReadinessChange: (Bool) -> Void

    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?
    @State private var requestGeneration = 0
    @State private var loadFailed = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let crop = PhotoGridLayout.crop(size, image: CGSize(width: photoItem.asset.pixelWidth,
                                                                 height: photoItem.asset.pixelHeight),
                                            fit: fit, side: tileSide, progress: fold)
            ZStack {
                if let image = image ?? (loadFailed ? nil : photoService.preview(for: photoItem.asset)) {
                    if fit {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: size.height)
                            .blur(radius: 34)
                            .opacity(0.52)
                            .accessibilityHidden(true)
                    }
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: fit ? .fit : .fill)
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(crop.scale)
                        .clipped()
                        .accessibilityHidden(true)
                } else if loadFailed {
                    Button {
                        loadImage(size)
                    } label: {
                        Label { Text("retry", tableName: "Swipe") } icon: { Image(systemName: "arrow.clockwise") }
                    }
                    .buttonStyle(.glass)
                } else {
                    ProgressView()
                }
            }
            .frame(width: size.width, height: size.height)
            .background(Color.black.allowsHitTesting(false))
            .environment(\.colorScheme, .dark)
            .mask {
                Rectangle()
                    .frame(width: crop.size.width, height: crop.size.height)
            }
            .onChange(of: image != nil, initial: true) { _, ready in onReadinessChange(ready) }
            .onChange(of: size, initial: true) { _, newSize in loadImage(newSize) }
            .onDisappear {
                cancelImageRequest()
                onReadinessChange(false)
            }
        }
        .allowsHitTesting(loadFailed)
    }

    private func cancelImageRequest() {
        requestGeneration += 1
        if let requestID { photoService.cancelImageRequest(requestID) }
        requestID = nil
    }

    private func loadImage(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        cancelImageRequest()
        let generation = requestGeneration
        if image != nil { onReadinessChange(true) }
        loadFailed = false
        let targetSize = CGSize(width: size.width * displayScale, height: size.height * displayScale)
        requestID = photoService.loadCardImage(for: photoItem.asset, targetSize: targetSize) { result, degraded in
            guard generation == requestGeneration else { return }
            if let result { image = result }
            if !degraded {
                requestID = nil
                loadFailed = image == nil
            }
        }
    }
}
