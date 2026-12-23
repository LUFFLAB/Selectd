import SwiftUI

/// 하루의 장면이 이어진 필름. 문질러서 옮기기만 하고 아무것도 정하지 않는다.
struct FilmStrip: View {
    let model: FeedModel
    /// 이번에 문질러서 옮긴 장면 수
    @State private var moved = 0

    private static let cell: CGFloat = 30
    private static let gap: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            let pitch = Self.cell + Self.gap
            let (pages, current) = model.nearby(Int(proxy.size.width / pitch / 2) + 3)
            ZStack {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                    let selected = model.position == .page(page.id)
                    thumbnail(page, selected: selected)
                        .position(x: proxy.size.width / 2 + CGFloat(index - current) * pitch
                                      + (index == current ? 0 : index < current ? -6 : 6),
                                  y: proxy.size.height / 2)
                }
            }
            .animation(.snappy(duration: 0.22), value: model.position)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(scrub(pitch: pitch, width: proxy.size.width))
        }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 18)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 18)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("feed.film")
        .accessibilityAdjustableAction { direction in _ = model.skim(by: direction == .increment ? 1 : -1) }
    }

    private func thumbnail(_ page: FeedModel.Page, selected: Bool) -> some View {
        let pending = model.isPending(page)
        return ShotImage(id: page.shots[0].id, size: .strip, fill: true)
            .frame(width: selected ? 38 : Self.cell, height: selected ? 50 : 40)
            .overlay(alignment: .bottomTrailing) {
                if page.shots.count > 1 {
                    Text(page.shots.count, format: .number)
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 1.5)
                        .padding(2)
                }
            }
            .clipShape(.rect(cornerRadius: 3))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 3).strokeBorder(.white, lineWidth: 2) }
            }
            .opacity(selected || !pending ? 1 : 0.5)
    }

    private func scrub(pitch: CGFloat, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard abs(value.translation.width) > 6 else { return }
                skim(by: -Int((value.translation.width / pitch).rounded()) - moved)
            }
            .onEnded { value in
                if abs(value.translation.width) <= 6 {
                    let side = value.location.x - width / 2
                    let shift = abs(side) < 20 ? 0 : side - (side > 0 ? 6 : -6)
                    skim(by: Int((shift / pitch).rounded()))
                }
                moved = 0
            }
    }

    private func skim(by steps: Int) {
        guard steps != 0 else { return }
        let done = model.skim(by: steps)
        moved += done
        if done != 0 { Haptic.cut.play() }
    }
}
