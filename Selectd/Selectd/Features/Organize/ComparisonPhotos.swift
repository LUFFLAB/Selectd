import Photos
import SwiftUI

enum PhotoArrangement: CaseIterable, Identifiable {
    case automatic, horizontal, vertical

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .automatic: "compare.auto"
        case .horizontal: "compare.horizontal"
        case .vertical: "compare.vertical"
        }
    }

    var symbol: String {
        switch self {
        case .automatic: "square.grid.2x2"
        case .horizontal: "rectangle.split.2x1"
        case .vertical: "rectangle.split.1x2"
        }
    }
}

struct ComparisonPhotos: View {
    let first: PHAsset
    let second: PHAsset
    let arrangement: PhotoArrangement
    let feedback: [String: PhotoDecision]
    let pick: (String) -> Void

    @State private var ready = Set<String>()
    @State private var zoom: CGFloat?
    @State private var pan: CGSize = .zero
    @GestureState private var magnification: CGFloat = 1
    @GestureState private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let gap: CGFloat = 6
            let ratio = CGFloat(max(1, first.pixelWidth)) / CGFloat(max(1, first.pixelHeight))
            let vertical = arrangement == .vertical || (arrangement == .automatic && ratio > width / max(1, height) && ratio >= 1)
            let showTools = height >= 365
            let available = max(1, height - (showTools ? 54 : 0))
            let w = vertical ? width : max(1, (width - gap) / 2)
            let h = vertical ? max(1, (available - gap) / 2) : available
            let photoWidth = min(w, h * ratio)
            let size = CGSize(width: photoWidth, height: photoWidth / ratio)
            let initial = Self.initialZoom(size: size, height: h, vertical: vertical)
            let scale = min(5, max(1, (zoom ?? initial) * magnification))
            let viewport = CGSize(width: min(w, size.width * scale), height: min(h, size.height * scale))
            let layout = vertical ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
            VStack(spacing: 10) {
                layout {
                    photo(first, size: size, viewport: viewport, scale: scale, initial: initial, label: vertical ? "compare.top" : "compare.left")
                    photo(second, size: size, viewport: viewport, scale: scale, initial: initial, label: vertical ? "compare.bottom" : "compare.right")
                }
                .frame(height: available)
                if showTools { zoomControls(initial: initial, scale: scale) }
            }
            .frame(width: width, height: height)
        }
        .onChange(of: arrangement) { zoom = nil; pan = .zero }
        .onChange(of: [first.localIdentifier, second.localIdentifier]) { _, ids in
            ready.formIntersection(ids)
        }
    }

    static func initialZoom(size: CGSize, height: CGFloat, vertical: Bool) -> CGFloat {
        guard !vertical, size.height > size.width, size.height > 0 else { return 1 }
        return min(2.4, max(1, height / size.height))
    }

    private func zoomControls(initial: CGFloat, scale: CGFloat) -> some View {
        HStack(spacing: 2) {
            ForEach(initial > 1.05 && abs(initial - 2) > 0.05 ? [1, 0, 2, 4] : [1, 2, 4], id: \.self) { factor in
                let value = factor == 0 ? initial : CGFloat(factor)
                let selected = abs(scale - value) <= 0.05
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                        zoom = factor == 0 ? nil : value
                        pan = .zero
                    }
                } label: {
                    Group {
                        if factor == 0 {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .accessibilityLabel("compare.fill")
                        } else {
                            Text(verbatim: "\(factor)×")
                        }
                    }
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(selected ? Color.canvas : .primary)
                        .frame(width: 42, height: 36)
                        .background(selected ? Color.primary : .clear, in: Capsule())
                        .frame(width: 46, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        .buttonStyle(.plain)
        .background(.thinMaterial, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("compare.zoom")
    }

    private func photo(_ asset: PHAsset, size: CGSize, viewport: CGSize, scale: CGFloat, initial: CGFloat, label: LocalizedStringKey) -> some View {
        let id = asset.localIdentifier
        let offset = clamped(CGSize(width: pan.width + drag.width, height: pan.height + drag.height), in: size, viewport: viewport, at: scale)
        let result = feedback[id]
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return Button {
            guard feedback.isEmpty, ready.contains(first.localIdentifier),
                  ready.contains(second.localIdentifier), drag == .zero, magnification == 1 else { return }
            pick(id)
        } label: {
            LibraryImage(asset: asset, pixels: 2100, fit: true) { loaded in
                if loaded { ready.insert(id) } else { ready.remove(id) }
            }
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale)
            .offset(offset)
            .frame(width: viewport.width, height: viewport.height)
            .overlay(alignment: .topLeading) {
                if asset.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .shadow(radius: 3)
                        .padding(14)
                }
            }
            .overlay {
                if let result {
                    let keep = result == .kept
                    Color.black.opacity(keep ? 0.12 : 0.5)
                    Label(keep ? "library.keep" : "common.delete", systemImage: keep ? "checkmark" : "trash")
                        .font(.headline)
                        .padding(.horizontal, 15).padding(.vertical, 11)
                        .background(keep ? Color.seafoam : Color.canvas, in: .rect(cornerRadius: 13))
                        .foregroundStyle(keep ? Color.accentColor : .primary)
                        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.88)))
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!ready.contains(first.localIdentifier) || !ready.contains(second.localIdentifier))
        .allowsHitTesting(feedback.isEmpty)
        .accessibilityLabel(Text(label))
        .accessibilityValue(asset.isFavorite ? String(localized: "home.action.favorite") : "")
        .accessibilityAddTraits(.isImage)
        .highPriorityGesture(zoomAndPan(in: size, viewport: viewport, initial: initial))
        .id(id)
    }

    private func zoomAndPan(in size: CGSize, viewport: CGSize, initial: CGFloat) -> some Gesture {
        let pinch = MagnifyGesture()
            .updating($magnification) { value, state, _ in state = value.magnification }
            .onEnded { value in
                zoom = max(1, min(5, (zoom ?? initial) * value.magnification))
                pan = clamped(pan, in: size, viewport: viewport, at: zoom ?? initial)
            }
        let move = DragGesture(minimumDistance: 10)
            .updating($drag) { value, state, _ in state = value.translation }
            .onEnded { value in
                let translation = value.translation
                let target = CGSize(width: pan.width + translation.width, height: pan.height + translation.height)
                pan = clamped(target, in: size, viewport: viewport, at: zoom ?? initial)
            }
        return pinch.simultaneously(with: move)
    }

    private func clamped(_ offset: CGSize, in size: CGSize, viewport: CGSize, at scale: CGFloat) -> CGSize {
        let x = max(0, size.width * scale - viewport.width) / 2
        let y = max(0, size.height * scale - viewport.height) / 2
        return CGSize(width: min(x, max(-x, offset.width)), height: min(y, max(-y, offset.height)))
    }
}
