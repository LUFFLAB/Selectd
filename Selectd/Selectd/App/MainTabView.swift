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
                "정리하기",
                systemImage: "square.stack.3d.up",
                value: .home
            ) {
                HomeView()
            }

            Tab(
                "라이브러리",
                systemImage: "photo.on.rectangle",
                value: .library
            ) {
                LibraryView()
            }

            Tab(
                "임시 삭제",
                systemImage: "trash",
                value: .trash
            ) {
                TrashView()
            }

            Tab(
                "설정",
                systemImage: "gearshape",
                value: .settings
            ) {
                Text("설정")
            }
        }
    }
}

#Preview {
    MainTabView()
}

enum AppTab: Int {
    case home, library, trash, settings
}
