import Photos
import SwiftUI

struct SettingsView: View {
    @Environment(PermissionManager.self) private var permission
    @Environment(\.openURL) private var openURL
    @AppStorage("haptic_enabled") private var hapticEnabled = true
    @State private var showsEmail = false

    private static let email = "a6gongi@naver.com"

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        AppearancePicker()
                        Toggle("settings.hapticFeedback", isOn: $hapticEnabled).tint(.green)
                        if permission.photoStatus == .limited { photoAccess }
                    }
                    Section {
                        link("settings.rateApp", "https://apps.apple.com/app/id6759592708?action=write-review")
                        Button {
                            openURL(URL(string: "mailto:\(Self.email)")!) { showsEmail = !$0 }
                        } label: {
                            row("settings.contact")
                        }
                    }
                    Section {
                        link("settings.privacyPolicy", "https://festive-manatee-1eb.notion.site/PhotoCleaner-31175887d6fa801bb2c9c61892c6d886?pvs=73")
                        link("settings.terms", "https://festive-manatee-1eb.notion.site/PhotoCleaner-31175887d6fa8087b17fefd3035461d6")
                    } footer: {
                        version
                    }
                }
                .listRowBackground(Color.primary.opacity(0.06))
            }
            .listSectionSpacing(20)
            .contentMargins(.top, 8, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .navigationTitle("tab.settings")
            .navigationBarTitleDisplayMode(.inline)
            // 메일 앱이 없으면 주소라도 가져갈 수 있게 한다.
            .alert(Self.email, isPresented: $showsEmail) {
                Button("settings.copyEmail") { UIPasteboard.general.string = Self.email }
                Button("common.cancel", role: .cancel) {}
            }
        }
    }

    /// 앱 안에서는 사진을 더 고를 수만 있고, 전체 접근으로 바꾸는 곳은 iOS 설정뿐이다.
    private var photoAccess: some View {
        Link(destination: URL(string: UIApplication.openSettingsURLString)!) {
            LabeledContent("settings.photos") {
                HStack {
                    Text("settings.photos.limited")
                    arrow
                }
            }
        }
    }

    private var version: some View {
        let number = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return Text(verbatim: "Selectd \(number)")
            .accessibilityLabel(String(localized: "settings.appVersion") + " " + number)
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
    }

    private func link(_ title: LocalizedStringKey, _ url: String) -> some View {
        Link(destination: URL(string: url)!) { row(title) }
    }

    private func row(_ title: LocalizedStringKey) -> some View {
        HStack {
            Text(title)
            Spacer()
            arrow
        }
    }

    private var arrow: some View {
        Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
    }
}
