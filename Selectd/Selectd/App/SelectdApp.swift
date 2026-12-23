//
//  SelectdApp.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import SwiftUI

enum AppAppearance: String {
    case system, light, dark

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@main
struct SelectdApp: App {
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @State private var permissionManager = PermissionManager()
    @State private var photoService = PhotoLibraryService()
    @State private var decisionManager = DecisionManager()
    @State private var trashManager = TrashManager()
    @State private var reviewManager = ReviewRequestManager()
    @State private var placeNames = PlaceNames()

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(appearance.scheme)
                .environment(permissionManager)
                .environment(photoService)
                .environment(decisionManager)
                .environment(trashManager)
                .environment(reviewManager)
                .environment(placeNames)
        }
    }
}
