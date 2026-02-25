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
                "tab.organize",
                systemImage: "square.stack.3d.up",
                value: .home
            ) {
                HomeView()
            }

            Tab(
                "tab.trash",
                systemImage: "trash",
                value: .trash
            ) {
                TrashView()
            }

            Tab(
                "tab.settings",
                systemImage: "gearshape",
                value: .settings,
                role: .search
            ) {
                SettingsView()
            }
        }
    }
}

#Preview {
    MainTabView()
}

enum AppTab: Int {
    case home, trash, settings
}
