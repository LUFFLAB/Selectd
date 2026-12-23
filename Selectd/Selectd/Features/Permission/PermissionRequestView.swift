import Photos
import SwiftUI

struct PermissionRequestView: View {
    @Environment(PermissionManager.self) private var permission
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opened = false
    @State private var requesting = false

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            ZStack {
                printFrame(.onboardingTrash)
                    .rotationEffect(.degrees(opened ? -13 : -2))
                    .offset(x: opened ? -25 : -4, y: opened ? -17 : -3)
                printFrame(.onboardingCat)
                    .rotationEffect(.degrees(opened ? 8 : 0))
                    .offset(x: opened ? 19 : 0, y: opened ? 12 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: 300)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.48, bounce: 0.18)) { opened = true }
            }
            SelectdWordmark(size: 43)
            Spacer(minLength: 0)
            if permission.photoStatus == .notDetermined {
                Button {
                    requesting = true
                    Task {
                        await permission.requestPhotoAccess()
                        requesting = false
                    }
                } label: {
                    Text("welcome.access").frame(maxWidth: .infinity, minHeight: 34)
                }
                .disabled(requesting)
            } else {
                Text("permission.allowInSettings").font(.body)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Text("permission.goToSettings").frame(maxWidth: .infinity, minHeight: 34)
                }
            }
        }
        .font(.headline)
        .multilineTextAlignment(.center)
        .buttonStyle(ActionButtonStyle())
        .padding(24)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [.seafoam, .canvas], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func printFrame(_ resource: ImageResource) -> some View {
        Image(resource)
            .resizable().scaledToFill()
            .frame(width: 210, height: 215)
            .clipShape(.rect(cornerRadius: 18))
            .padding(7)
            .background(.white, in: .rect(cornerRadius: 24))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
    }
}
