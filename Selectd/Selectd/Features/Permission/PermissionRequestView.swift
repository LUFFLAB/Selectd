import Photos
import SwiftUI

struct PermissionRequestView: View {
    @Environment(PermissionManager.self) private var permission
    @Environment(\.openURL) private var openURL
    @State private var requesting = false

    var body: some View {
        VStack(spacing: 26) {
            Image(.onboardingCat).resizable().scaledToFit()
                .clipShape(.rect(cornerRadius: 24))
                .frame(maxHeight: .infinity)
                .accessibilityHidden(true)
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
