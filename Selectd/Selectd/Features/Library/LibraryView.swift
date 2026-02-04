//
//  LibraryView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Photos
import SwiftUI

/// 전체 사진 라이브러리를 그리드 형태로 보여주는 뷰
struct LibraryView: View {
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
            .navigationTitle("라이브러리")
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
        .onAppear {
            photoService.loadThumbnail(for: asset) { image in
                thumbnail = image
            }
        }
    }
}

#Preview {
    LibraryView()
        .environment(PhotoLibraryService())
}
