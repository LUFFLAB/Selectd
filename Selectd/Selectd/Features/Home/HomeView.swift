//
//  HomeView.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import Photos
import SwiftUI

/// Tinder 스타일 카드 스택으로 사진을 한 장씩 결정하는 뷰 (MVVM)
struct HomeView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(DecisionManager.self) private var decisionManager
    
    @State private var viewModel: HomeViewModel?
    @State private var currentSwipeOffset: CGFloat = 0
    
    var body: some View {
        NavigationStack {
            Group {
                if let viewModel = viewModel {
                    contentView(viewModel: viewModel)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("사진 정리")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 앨범 선택 드롭다운
                ToolbarItem(placement: .topBarLeading) {
                    if let viewModel = viewModel {
                        albumPicker(viewModel: viewModel)
                    }
                }
                
                // 진행 상황
                ToolbarItem(placement: .topBarTrailing) {
                    if let viewModel = viewModel, viewModel.hasPhotos {
                        Text(viewModel.progressText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .task {
                if viewModel == nil {
                    viewModel = HomeViewModel(
                        photoService: photoService,
                        decisionManager: decisionManager
                    )
                    await viewModel?.loadAlbums()
                    await viewModel?.loadPhotos()
                }
            }
        }
    }
    
    // MARK: - Content View
    
    @ViewBuilder
    private func contentView(viewModel: HomeViewModel) -> some View {
        ZStack {
            if !viewModel.hasPhotos {
                emptyStateView
            } else if viewModel.isCompleted {
                completionView(viewModel: viewModel)
            } else {
                cardStackContainer(viewModel: viewModel)
            }
        }
    }
    
    // MARK: - Card Stack Container with Side Indicators
    
    @ViewBuilder
    private func cardStackContainer(viewModel: HomeViewModel) -> some View {
        ZStack {
            // 배경 색상
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
            
            // 카드 스택 (인디케이터를 카드 내부로 이동)
            cardStackView(viewModel: viewModel)
        }
    }
    
    // MARK: - Card Stack View
    
    @ViewBuilder
    private func cardStackView(viewModel: HomeViewModel) -> some View {
        ZStack {
            ForEach(viewModel.visibleCardIndices, id: \.self) { index in
                if index < viewModel.photoItems.count {
                    PhotoCardView(
                        photoItem: viewModel.photoItems[index],
                        onSwipeLeft: {
                            viewModel.handleSwipeLeft(at: index)
                        },
                        onSwipeRight: {
                            viewModel.handleSwipeRight(at: index)
                        },
                        swipeOffset: index == viewModel.currentCardIndex ? currentSwipeOffset : 0,
                        onSwipeChanged: { offset in
                            if index == viewModel.currentCardIndex {
                                currentSwipeOffset = offset
                            }
                        }
                    )
                    .id(viewModel.photoItems[index].id) // 고유 ID 뷰 식별 (앨범 변경시 최상단 카드 변경)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 40)
                    .zIndex(Double(viewModel.photoItems.count - index))
                    .scaleEffect(viewModel.scaleForCard(at: index))
                    .offset(y: viewModel.offsetForCard(at: index))
                }
            }
        }
    }
    
    // MARK: - Album Picker
    
    @ViewBuilder
    private func albumPicker(viewModel: HomeViewModel) -> some View {
        Menu {
            ForEach(viewModel.albums) { album in
                Button {
                    Task {
                        // 스와이프 offset 초기화
                        currentSwipeOffset = 0
                        // 앨범 선택 및 사진 로드
                        await viewModel.selectAlbum(album)
                    }
                } label: {
                    HStack {
                        Text(album.title)
                        Spacer()
                        Text("\(album.photoCount)")
                            .foregroundStyle(.secondary)
                        if album.id == viewModel.selectedAlbum.id {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "folder.fill")
                    .font(.subheadline)
                Text(viewModel.selectedAlbum.title)
                    .font(.subheadline)
                Image(systemName: "chevron.down")
                    .font(.caption)
            }
            .foregroundStyle(.primary)
        }
    }
    
    // MARK: - Empty & Completion Views
    
    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 80))
                .foregroundStyle(.secondary)
            Text("사진이 없습니다")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }
    
    @ViewBuilder
    private func completionView(viewModel: HomeViewModel) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.green)
            Text("모든 사진을 확인했습니다!")
                .font(.title2)
                .fontWeight(.semibold)
            
            Button {
                viewModel.resetAndReload()
            } label: {
                Text("처음부터 다시")
                    .font(.headline)
                    .padding()
                    .frame(maxWidth: 200)
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding(.top, 20)
        }
    }
}

#Preview {
    HomeView()
        .environment(PhotoLibraryService())
        .environment(DecisionManager())
}
