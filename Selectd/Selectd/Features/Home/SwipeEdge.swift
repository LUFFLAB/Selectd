import SwiftUI

struct PageMotion: ViewModifier, Animatable {
    let depth: Int
    let size: CGSize
    var offset: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: CGSize.AnimatableData {
        get { offset.animatableData }
        set { offset.animatableData = newValue }
    }

    func body(content: Content) -> some View {
        let page = PhotoSwipe.page(depth: depth, size: size, offset: reduceMotion ? .zero : offset)
        let shape = RoundedRectangle(cornerRadius: page.radius, style: .continuous)
        content
            .clipShape(shape)
            .overlay {
                if depth == 0, offset.width != 0 {
                    shape.strokeBorder(.white.opacity(0.28 * page.radius / 32), lineWidth: 1)
                    SwipeEdge(distance: offset.width, size: size)
                }
            }
            .shadow(color: .black.opacity(depth == 0 ? 0.32 * page.radius / 32 : 0), radius: 14, y: 6)
            .scaleEffect(page.scale)
            .rotationEffect(.degrees(page.rotation))
            .offset(page.position)
    }
}

private struct SwipeEdge: View {
    let distance: CGFloat
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let deleting = distance < 0
        let progress = min(1, abs(distance) / SwipeAction.threshold(for: size.width))
        let color = deleting ? Color(red: 0.97, green: 0.20, blue: 0.28) : Color(red: 0, green: 0.66, blue: 0.49)
        let symbol = deleting ? (progress < 1 ? "trash" : "trash.fill") : "checkmark"
        Image(systemName: symbol)
            .font(.system(size: deleting ? 28 : 32, weight: deleting ? .semibold : .bold))
            .foregroundStyle(.white)
            .frame(width: 66, height: 66)
            .background(color.opacity(0.6 + progress * 0.4), in: .circle)
            .overlay { Circle().strokeBorder(.white, lineWidth: progress < 1 ? 2 : 3) }
            .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
            .scaleEffect(reduceMotion ? 1 : 0.67 + 0.33 * progress)
            .opacity(min(1, progress * 2.4))
            .padding(.horizontal, 26)
            .padding(.top, size.height * 0.24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: deleting ? .topTrailing : .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
