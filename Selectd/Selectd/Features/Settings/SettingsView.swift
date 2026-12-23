//
//  SettingsView.swift
//  Selectd
//
//  Created by bishoe01 on 2/14/26.
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel = SettingsViewModel()
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @AppStorage("haptic_enabled") private var hapticEnabled: Bool = true

    var body: some View {
        NavigationStack {
            settingsList(viewModel: viewModel)
                .navigationTitle("tab.settings")
                .toolbar { Button("common.done") { dismiss() } }
        }
        .preferredColorScheme(appearance.scheme)
    }

    // MARK: - Settings List

    @ViewBuilder
    private func settingsList(viewModel: SettingsViewModel) -> some View {
        List {
            generalSection()
            appInfoSection(viewModel: viewModel)
            feedbackSection(viewModel: viewModel)
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
    }

    // 일반 설정

    @ViewBuilder
    private func generalSection() -> some View {
        Section {
            Picker(selection: $appearance) {
                Text("appearance.system").tag(AppAppearance.system)
                Text("appearance.light").tag(AppAppearance.light)
                Text("appearance.dark").tag(AppAppearance.dark)
            } label: {
                Label("appearance.title", systemImage: "circle.lefthalf.filled")
            }
            Toggle(isOn: $hapticEnabled) {
                Label("settings.hapticFeedback", systemImage: "hand.tap")
            }
        } header: {
            Text("settings.general")
        }
    }

    // 앱 정보

    @ViewBuilder
    private func appInfoSection(viewModel: SettingsViewModel) -> some View {
        Section {
            HStack {
                Text(verbatim: "Selectd").font(.headline).accessibilityLabel("settings.appVersion")
                Spacer()
                Text(viewModel.appVersion)
                    .foregroundStyle(.secondary)
            }

            Link(destination: URL(string: "https://festive-manatee-1eb.notion.site/PhotoCleaner-31175887d6fa801bb2c9c61892c6d886?pvs=73")!) {
                Label("settings.privacyPolicy", systemImage: "hand.raised")
            }

            Link(destination: URL(string: "https://festive-manatee-1eb.notion.site/PhotoCleaner-31175887d6fa8087b17fefd3035461d6")!) {
                Label("settings.terms", systemImage: "doc.text")
            }
        } header: {
            Text("settings.appInfo")
        }
    }

    // 피드백 섹션
    @ViewBuilder
    private func feedbackSection(viewModel: SettingsViewModel) -> some View {
        Section {
            Button {
                viewModel.requestReview()
            } label: {
                Label("settings.rateApp", systemImage: "star.fill")
            }

            Link(destination: URL(string: "mailto:a6gongi@naver.com")!) {
                Label("settings.contact", systemImage: "envelope")
            }
        } header: {
            Text("settings.feedback")
        }
    }
}
