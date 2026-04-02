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
    @State private var photoService = PhotoLibraryService()
    @State private var decisionManager = DecisionManager()
    @State private var trashManager = TrashManager()
    @State private var reviewManager = ReviewRequestManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(permissionManager)
                .environment(photoService)
                .environment(decisionManager)
                .environment(trashManager)
                .environment(reviewManager)
        }
    }
}
