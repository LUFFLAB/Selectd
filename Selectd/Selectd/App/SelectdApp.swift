//
//  SelectdApp.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import SwiftUI

@main
struct SelectdApp: App {
    @State private var permissionManager = PermissionManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(permissionManager)
        }
    }
}
