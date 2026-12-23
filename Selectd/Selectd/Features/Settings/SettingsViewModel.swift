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
    var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    func requestReview() {
        guard let scene = UIApplication.shared.connectedScenes.first(where: {
            $0.activationState == .foregroundActive
        }) as? UIWindowScene else { return }
        AppStore.requestReview(in: scene)
    }
}
