//
//  SettingsViewModel.swift
//  Selectd
//
//  Created by bishoe01 on 2/14/26.
//

import Foundation
import StoreKit

@Observable
@MainActor
final class SettingsViewModel {
    private let decisionManager: DecisionManager

    // MARK: - Undo Settings

    var maxUndoCount: Int {
        decisionManager.maxUndoCount
    }

    // MARK: - App Info

    var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    // MARK: - Init

    init(decisionManager: DecisionManager) {
        self.decisionManager = decisionManager
    }

    // MARK: - Actions

    func requestReview() {
        guard let scene = UIApplication.shared.connectedScenes.first(where: {
            $0.activationState == .foregroundActive
        }) as? UIWindowScene else { return }
        AppStore.requestReview(in: scene)
    }

    func resetOnboarding() {
        UserDefaults.standard.set(false, forKey: "hasCompletedOnboarding")
    }
}
