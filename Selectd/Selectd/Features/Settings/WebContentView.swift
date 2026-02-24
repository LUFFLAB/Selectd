//
//  WebContentView.swift
//  Selectd
//
//  Created by bishoe01 on 2/24/26.
//

import SwiftUI
import WebKit

struct WebContentView: View {
    let title: String
    let url: URL

    @State private var webPage = WebPage()

    var body: some View {
        WebView(webPage)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                webPage.load(URLRequest(url: url))
            }
    }
}
