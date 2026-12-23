import Photos
import SwiftUI

struct WipePair: Equatable {
    let left: PHAsset
    let right: PHAsset
}

struct WipeView: View {
    let pair: WipePair
    @AppStorage("haptic_enabled") private var hapticEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fraction: CGFloat = 0.5
    @GestureState private var dragging = false

    var body: some View {
        GeometryReader { proxy in
            let scale = min(
                proxy.size.width / CGFloat(max(1, pair.left.pixelWidth)),
                proxy.size.height / CGFloat(max(1, pair.left.pixelHeight))
            )
            let width = CGFloat(pair.left.pixelWidth) * scale
            let height = CGFloat(pair.left.pixelHeight) * scale
            let x = width * fraction
            ZStack {
                ZStack {
                    pane(pair.left, width: x, alignment: .leading)
                    pane(pair.right, width: width - x, alignment: .trailing)
                    Rectangle()
                        .fill(.white)
                        .frame(width: 2)
                        .shadow(color: .black.opacity(0.55), radius: 2)
                        .position(x: x, y: height / 2)
                }
                .clipShape(.rect(cornerRadius: 16))

                Image(systemName: "arrow.left.and.right")
                    .font(.body.bold())
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular, in: Circle())
                    .scaleEffect(dragging && !reduceMotion ? 1.12 : 1)
                    .animation(.snappy, value: dragging)
                    .position(x: x, y: height / 2)
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($dragging) { _, state, _ in state = true }
                .onChanged { value in
                    let progress = value.location.x / max(1, width)
                    fraction = abs(progress - 0.5) < 0.012 ? 0.5 : min(1, max(0, progress))
                }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("divider", tableName: "Wipe"))
            .accessibilityValue(Text(Double(fraction), format: .percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: fraction = min(1, fraction + 0.1)
                case .decrement: fraction = max(0, fraction - 0.1)
                @unknown default: break
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onChange(of: pair) {
            fraction = 0.5
        }
        .sensoryFeedback(.selection, trigger: fraction == 0.5) { _, centered in
            centered && hapticEnabled
        }
    }

    private func pane(_ asset: PHAsset, width: CGFloat, alignment: Alignment) -> some View {
        LibraryImage(asset: asset, pixels: 2100, fit: true)
            .id(asset.localIdentifier)
            .mask(alignment: alignment) {
                Rectangle().frame(width: width)
            }
    }
}
