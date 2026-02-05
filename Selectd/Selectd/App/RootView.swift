//
//  RootView.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import SwiftUI

struct RootView: View {
    @Environment(PermissionManager.self) private var permissionManager
    
    @State private var hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")

    var body: some View {
        Group {
            if !hasCompletedOnboarding {
                OnboardingView(isOnboardingComplete: $hasCompletedOnboarding)
            } else if permissionManager.hasPhotoAccess {
                MainTabView()
            } else {
                PermissionRequestView()
            }
        }
    }
}

#Preview {
    RootView()
        .environment(PermissionManager())
}
