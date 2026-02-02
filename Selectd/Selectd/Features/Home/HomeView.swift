//
//  HomeView.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import Photos
import SwiftUI

struct HomeView: View {
    @Environment(PhotoLibraryService.self) private var photoService

    private let columns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(photoService.assets, id: \.localIdentifier) { asset in
                        PhotoThumbnailView(asset: asset)
                            .aspectRatio(1, contentMode: .fill)
                    }
                }
            }
            .navigationTitle("사진")
            .task {
                await photoService.fetchPhotos()
            }
        }
    }
}

struct PhotoThumbnailView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    let asset: PHAsset

    @State private var thumbnail: UIImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                }
            }
        }
        .onAppear {
            photoService.loadThumbnail(for: asset) { image in
                thumbnail = image // 저화질 먼저 → 고화질로 교체
            }
        }
    }
}

#Preview {
    HomeView()
        .environment(PhotoLibraryService())
}
