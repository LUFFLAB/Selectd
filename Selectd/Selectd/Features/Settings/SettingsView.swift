//
//  SettingsView.swift
//  Selectd
//
//  Created by bishoe01 on 2/14/26.
//

import SwiftUI

struct SettingsView: View {
    @Environment(DecisionManager.self) private var decisionManager

    @State private var viewModel: SettingsViewModel?
    @State private var showOnboardingResetAlert = false
    @AppStorage("haptic_enabled") private var hapticEnabled: Bool = true

    var body: some View {
        NavigationStack {
            Group {
                if let viewModel = viewModel {
                    settingsList(viewModel: viewModel)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("tab.settings")
        }
        .task {
            if viewModel == nil {
                viewModel = SettingsViewModel(decisionManager: decisionManager)
            }
        }
        .alert("settings.resetOnboarding.title", isPresented: $showOnboardingResetAlert) {
            Button("common.cancel", role: .cancel) {}
            Button("settings.reset") {
                viewModel?.resetOnboarding()
            }
        } message: {
            Text("settings.resetOnboarding.message")
        }
    }

    // MARK: - Settings List

    @ViewBuilder
    private func settingsList(viewModel: SettingsViewModel) -> some View {
        List {
//            generalSection(viewModel: viewModel)
            generalSection()
            appInfoSection(viewModel: viewModel)
            feedbackSection(viewModel: viewModel)
            tutorialSection()
        }
    }

    // 일반 설정

    @ViewBuilder
    private func generalSection() -> some View {
        Section {
            Toggle(isOn: $hapticEnabled) {
                Label("settings.hapticFeedback", systemImage: "hand.tap")
            }
        } header: {
            Text("settings.general")
        }
    }

    // 프리미엄 관련

//
//    @ViewBuilder
//    private func generalSection(viewModel: SettingsViewModel) -> some View {
//        Section {
//            HStack {
//                Label("되돌리기 최대 횟수", systemImage: "arrow.uturn.backward")
//                Spacer()
//                Text("\(viewModel.maxUndoCount)회")
//                    .foregroundStyle(.secondary)
//            }
//
//            // Premium hint
//            HStack {
//                Image(systemName: "crown.fill")
//                    .foregroundStyle(.yellow)
//                    .font(.caption)
//                Text("프리미엄으로 업그레이드하면 최대 50회까지 되돌리기가 가능합니다")
//                    .font(.caption)
//                    .foregroundStyle(.secondary)
//            }
//            .listRowSeparator(.hidden, edges: .bottom)
//        } header: {
//            Text("일반")
//        }
//    }

    // 앱 정보

    @ViewBuilder
    private func appInfoSection(viewModel: SettingsViewModel) -> some View {
        Section {
            HStack {
                Label("settings.appVersion", systemImage: "info.circle")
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

    // 피드백 섹션
    @ViewBuilder
    private func tutorialSection() -> some View {
        Section {
            Button {
                showOnboardingResetAlert = true
            } label: {
                Label("settings.showOnboardingAgain", systemImage: "arrow.counterclockwise")
            }
        } header: {
            Text("settings.howToUse")
        }
    }
}

#Preview {
    SettingsView()
        .environment(DecisionManager())
}
