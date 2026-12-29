import SwiftUI

extension View {
    /// 고른 사진에만 사진 앱과 같은 체크를 붙인다. 고르지 않은 사진 위에는 아무것도 그리지 않는다.
    func checked(_ on: Bool) -> some View {
        overlay { if on { Color.white.opacity(0.28) } }
            .overlay(alignment: .bottomTrailing) {
                if on {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .blue)
                        .background(.white, in: Circle().inset(by: 1))
                        .padding(6)
                }
            }    }
}
