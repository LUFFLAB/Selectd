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

    var body: some View {
        NavigationStack {
            Group {
                if let viewModel = viewModel {
                    settingsList(viewModel: viewModel)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("설정")
        }
        .task {
            if viewModel == nil {
                viewModel = SettingsViewModel(decisionManager: decisionManager)
            }
        }
        .alert("온보딩 초기화", isPresented: $showOnboardingResetAlert) {
            Button("취소", role: .cancel) {}
            Button("초기화") {
                viewModel?.resetOnboarding()
            }
        } message: {
            Text("앱을 다시 시작하면 온보딩이 표시됩니다.")
        }
    }

    // MARK: - Settings List

    @ViewBuilder
    private func settingsList(viewModel: SettingsViewModel) -> some View {
        List {
//            generalSection(viewModel: viewModel)
            appInfoSection(viewModel: viewModel)
            feedbackSection(viewModel: viewModel)
            tutorialSection()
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
                Label("앱 버전", systemImage: "info.circle")
                Spacer()
                Text(viewModel.appVersion)
                    .foregroundStyle(.secondary)
            }

            Link(destination: URL(string: "https://festive-manatee-1eb.notion.site/PhotoCleaner-31175887d6fa801bb2c9c61892c6d886?pvs=73")!) {
                Label("개인정보 처리방침", systemImage: "hand.raised")
            }

            Link(destination: URL(string: "https://festive-manatee-1eb.notion.site/PhotoCleaner-31175887d6fa8087b17fefd3035461d6")!) {
                Label("이용약관", systemImage: "doc.text")
            }
        } header: {
            Text("앱 정보")
        }
    }

    // 피드백 섹션
    @ViewBuilder
    private func feedbackSection(viewModel: SettingsViewModel) -> some View {
        Section {
            Button {
                viewModel.requestReview()
            } label: {
                Label("앱 평가하기", systemImage: "star.fill")
            }

            Link(destination: URL(string: "mailto:a6gongi@naver.com")!) {
                Label("문의하기", systemImage: "envelope")
            }
        } header: {
            Text("피드백")
        }
    }

    // 피드백 섹션
    @ViewBuilder
    private func tutorialSection() -> some View {
        Section {
            Button {
                showOnboardingResetAlert = true
            } label: {
                Label("온보딩 다시 보기", systemImage: "arrow.counterclockwise")
            }
        } header: {
            Text("사용법")
        }
    }
}

#Preview {
    SettingsView()
        .environment(DecisionManager())
}
