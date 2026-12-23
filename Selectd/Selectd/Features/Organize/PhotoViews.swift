import Photos
import SwiftUI

struct LibraryImage: View {
    @Environment(PhotoLibraryService.self) private var photos
    let asset: PHAsset
    var pixels: CGFloat = 320
    var fit = false
    var reportReady: ((Bool) -> Void)?

    @State private var image: UIImage?
    @State private var request: PHImageRequestID?
    @State private var generation = 0
    @State private var isUnavailable = false

    var body: some View {
        Rectangle()
            .fill(fit ? Color.clear : Color.secondary.opacity(0.09))
            .overlay {
                if let image = image ?? (isUnavailable ? nil : photos.preview(for: asset)) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: fit ? .fit : .fill)
                } else if isUnavailable {
                    Image(systemName: "icloud.slash").foregroundStyle(.secondary)
                } else if fit {
                    ProgressView()
                }
            }
            .clipped()
            .onChange(of: image != nil) { _, ready in reportReady?(ready) }
            .onAppear { load() }
            .onChange(of: asset.localIdentifier) { load() }
            .onDisappear { cancel() }
            .accessibilityHidden(true)
    }

    private func cancel() {
        generation += 1
        if let request { photos.cancelImageRequest(request) }
        request = nil
    }

    private func load() {
        cancel()
        image = nil
        isUnavailable = false
        let size = CGSize(width: pixels, height: pixels)
        let version = generation
        request = photos.loadCardImage(for: asset, targetSize: size) { loaded, degraded in
            guard version == generation else { return }
            if let loaded { image = loaded }
            if !degraded { isUnavailable = image == nil }
        }
    }
}

struct SelectablePhotoGrid<Cell: View>: View {
    let assets: [PHAsset]
    let selecting: Bool
    @Binding var selection: Set<String>
    @ViewBuilder let cell: (PHAsset) -> Cell

    var body: some View {
        GeometryReader { proxy in
            let gap = PhotoGridLayout.gap
            let columns = 3
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: columns), spacing: gap) {
                    ForEach(assets, id: \.localIdentifier, content: cell)
                }
                .modifier(PhotoRangeSelection(ids: selecting ? assets.map(\.localIdentifier) : [],
                                              pitch: (proxy.size.width + gap) / CGFloat(columns),
                                              columns: columns, selection: $selection))
            }
        }
    }
}

struct PhotoCheck: View {
    let id: String
    let selected: Bool
    var font: Font = .title2.weight(.semibold)
    @Environment(\.previewedPhotos) private var preview

    var body: some View {
        let showing = preview.contains(id)
        Image(systemName: selected || showing ? "checkmark.circle.fill" : "circle")
            .font(font)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, Color(red: 0, green: 0.46, blue: 0.42))
            .background(.black.opacity(0.18), in: Circle())
            .shadow(color: .black.opacity(0.18), radius: 2)
            .scaleEffect(showing ? 1.12 : 1)
            .padding(6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension PHAsset {
    var displayDate: String {
        creationDate?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "photo.item")
    }
}

func photoCount(_ count: Int) -> String {
    String(format: String(localized: "common.photoCount"), count)
}

struct ZoomablePhoto: View {
    let asset: PHAsset
    var alternatives: [PHAsset] = []
    var onReady: ((String, Bool) -> Void)?
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @GestureState private var drag: CGSize = .zero
    @GestureState private var magnification: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        GeometryReader { proxy in
            let scale = min(5, max(1, zoom * magnification))
            let ratio = min(proxy.size.width / CGFloat(max(1, asset.pixelWidth)), proxy.size.height / CGFloat(max(1, asset.pixelHeight)))
            let size = CGSize(width: CGFloat(asset.pixelWidth) * ratio, height: CGFloat(asset.pixelHeight) * ratio)
            let bounds = alternatives.isEmpty ? size : proxy.size
            let viewport = CGSize(width: min(bounds.width, size.width * scale), height: min(bounds.height, size.height * scale))
            frames
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .offset(clamp(CGSize(width: pan.width + drag.width, height: pan.height + drag.height),
                              image: size, bounds: bounds, scale: scale))
                .frame(width: viewport.width, height: viewport.height)
                .clipShape(.rect(cornerRadius: 16))
                .frame(width: proxy.size.width, height: proxy.size.height)
                .contentShape(Rectangle())
                .gesture(MagnifyGesture().updating($magnification) { value, state, _ in
                    state = value.magnification
                }.onEnded { value in
                    zoom = min(5, max(1, zoom * value.magnification))
                    pan = clamp(pan, image: size, bounds: bounds, scale: zoom)
                })
                .simultaneousGesture(DragGesture().updating($drag) { value, state, _ in
                    state = value.translation
                }.onEnded { value in
                    if zoom > 1 {
                        pan = clamp(CGSize(width: pan.width + value.translation.width, height: pan.height + value.translation.height),
                                    image: size, bounds: bounds, scale: zoom)
                    }
                })
                .onTapGesture(count: 2) {
                    withAnimation(reducedMotion ? nil : .snappy) {
                        zoom = zoom > 1 ? 1 : 2.5
                        pan = .zero
                    }
                }
        }
    }

    private var frames: some View {
        ZStack {
            ForEach(alternatives.isEmpty ? [asset] : alternatives, id: \.localIdentifier) { frame in
                LibraryImage(asset: frame, pixels: alternatives.isEmpty ? 2100 : 1200, fit: true) { ready in
                    onReady?(frame.localIdentifier, ready)
                }
                .opacity(frame.localIdentifier == asset.localIdentifier ? 1 : 0)
                .transaction { $0.animation = nil }
            }
        }
    }

    private func clamp(_ offset: CGSize, image: CGSize, bounds: CGSize, scale: CGFloat) -> CGSize {
        let x = max(0, image.width * scale - bounds.width) / 2
        let y = max(0, image.height * scale - bounds.height) / 2
        return CGSize(width: min(x, max(-x, offset.width)), height: min(y, max(-y, offset.height)))
    }
}

func itemCount(_ count: Int) -> String {
    String(format: String(localized: "media.count"), count)
}

extension View {
    func videoBadge(for asset: PHAsset) -> some View {
        overlay(alignment: .topTrailing) {
            if asset.mediaType == .video {
                let seconds = asset.duration.isFinite ? asset.duration.rounded(.down) : 0
                HStack(spacing: 4) {
                    Image(systemName: "play.fill").font(.caption2)
                    Text(Duration.seconds(seconds), format: .time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
                        .monospacedDigit()
                }
                .font(.caption.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 4)
                .background(.black.opacity(0.55), in: Capsule())
                .padding(5)
            }
        }
    }
}

struct ReviewBackdrop: View {
    let asset: PHAsset
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Color.canvas
            .overlay {
                if !reduceTransparency {
                    LibraryImage(asset: asset, pixels: 128)
                        .scaleEffect(1.16)
                        .blur(radius: 56)
                        .opacity(0.26)
                        .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .top, endPoint: .bottom))
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
