import Photos
import SwiftUI

/// 비슷한 열두 컷 가운데 하나에 동그라미가 그려진다. 앱이 하는 일을 허락받기 전에 그대로 만져 볼 수 있다.
struct PermissionRequestView: View {
    @Environment(PermissionManager.self) private var permission
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var circled: Set<Int> = []
    @State private var requesting = false

    /// 같은 사진을 조금씩 다르게 잡은 열두 컷
    private static let takes: [(scale: CGFloat, x: CGFloat, y: CGFloat, tilt: Double)] = [
        (1.22, 0.08, 0.04, -6), (1.16, -0.05, 0.03, 3), (1.14, 0.05, 0.05, -2), (1.24, 0.06, -0.05, 5),
        (1.08, 0.02, 0.02, -1), (1.34, -0.1, -0.02, 7), (1.3, 0.09, 0.05, -8), (1.02, 0, 0, 0),
        (1.36, 0.1, 0.02, 2), (1.2, -0.04, -0.05, -4), (1.28, 0.05, 0.06, 6), (1.18, -0.03, -0.05, -3),
    ]

    var body: some View {
        VStack(spacing: 26) {
            GeometryReader { proxy in
                let layout = SheetLayout(count: Self.takes.count, aspect: 0.92, in: proxy.size, gap: 5)
                ForEach(Self.takes.indices, id: \.self) { index in
                    let rect = layout.frames[index]
                    frame(index)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
            .padding(.top, 20)
            Text(verbatim: "Selectd")
                .font(.system(size: 44, weight: .semibold))
                .tracking(-1.4)
                .accessibilityAddTraits(.isHeader)
            action
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 650))
            if circled.isEmpty { circled = [7] }
        }
    }

    private func frame(_ index: Int) -> some View {
        let take = Self.takes[index]
        let on = circled.contains(index)
        return Button {
            if circled.remove(index) == nil { circled.insert(index) }
            Haptic.circle.play()
        } label: {
            GeometryReader { box in
                Image(.onboardingCat).resizable().scaledToFill()
                    .frame(width: box.size.width, height: box.size.height, alignment: .trailing)
                    .scaleEffect(take.scale)
                    .rotationEffect(.degrees(take.tilt))
                    .offset(x: box.size.width * take.x, y: box.size.height * take.y)
            }
                .clipped()
                .overlay {
                    GreaseMark(kind: .circle, progress: on ? 1 : 0, seed: index)
                        .opacity(on ? 1 : 0)
                        .animation(reduceMotion ? nil : on ? .easeOut(duration: 0.42) : .easeIn(duration: 0.1), value: on)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var action: some View {
        if permission.photoStatus == .notDetermined {
            button("welcome.access") {
                requesting = true
                Task {
                    await permission.requestPhotoAccess()
                    requesting = false
                }
            }
            .disabled(requesting)
        } else {
            VStack(spacing: 14) {
                Text("permission.allowInSettings").font(.subheadline).foregroundStyle(.white.opacity(0.7))
                button("permission.goToSettings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        }
    }

    private func button(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(.white, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
