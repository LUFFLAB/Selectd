//
//  RootView.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import SwiftUI

struct RootView: View {
    @Environment(PermissionManager.self) private var permissionManager

    var body: some View {
        Group {
            if permissionManager.hasPhotoAccess {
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
