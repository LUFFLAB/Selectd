//
//  MainTabView.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import SwiftUI

struct MainTabView: View {
    @State private var selectedTab: AppTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(
                "Home",
                systemImage: "house",
                value: .home
            ) {
                Text("Home")
            }

            Tab(
                "Library",
                systemImage: "photo.on.rectangle",
                value: .library
            ) {
                Text("Library")
            }

            Tab(
                "Review",
                systemImage: "checklist",
                value: .review
            ) {
                Text("Review")
            }

            Tab(
                "Settings",
                systemImage: "gearshape",
                value: .settings,
                role: .search
            ) {
                Text("Settings")
            }
        }
    }
}

#Preview {
    MainTabView()
}

enum AppTab: Int {
    case home, library, review, settings
}
