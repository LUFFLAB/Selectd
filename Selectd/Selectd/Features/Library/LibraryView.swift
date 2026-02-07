//
//  LibraryView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import SwiftUI

struct LibraryView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(DecisionManager.self) private var decisionManager
    
    @State private var viewModel: LibraryViewModel?
    @State private var categories: [PhotoCategory] = []
    @State private var categoryCounts: [UUID: Int] = [:]
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(categories) { category in
                        NavigationLink(value: category) {
                            CategoryListCard(
                                category: category,
                                photoCount: categoryCounts[category.id] ?? 0
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("정리 추천")
            .navigationDestination(for: PhotoCategory.self) { category in
                if let viewModel = viewModel {
                    CategoryDetailView(category: category, viewModel: viewModel)
                }
            }
            .task {
                if viewModel == nil {
                    viewModel = LibraryViewModel(
                        photoService: photoService,
                        decisionManager: decisionManager
                    )
                    await loadCategories()
                }
            }
        }
    }
    
    private func loadCategories() async {
        guard let viewModel = viewModel else { return }
        
        categories = await viewModel.loadCategories()
        
        for category in categories {
            let count = await viewModel.photoCount(for: category)
            categoryCounts[category.id] = count
        }
    }
}

// MARK: - Category List Card (단일 컬럼, 얇고 긴 카드)

struct CategoryListCard: View {
    let category: PhotoCategory
    let photoCount: Int
    
    var body: some View {
        ZStack {
            LinearGradient(
                colors: category.gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            HStack(spacing: 12) {
                Image(systemName: category.icon)
                    .font(.system(size: 24))
                    .foregroundStyle(.white)
                    .frame(width: 40)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(category.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    
                    Text(category.subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                }
                
                Spacer()
                
                if photoCount > 0 {
                    VStack(spacing: 2) {
                        Text("\(photoCount)")
                            .font(.title3)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                        Text("장")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .frame(height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.1), radius: 4)
    }
}

// MARK: - Category Detail View (카드 스와이프)

struct CategoryDetailView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(DecisionManager.self) private var decisionManager
    
    let category: PhotoCategory
    let viewModel: LibraryViewModel
    
    @State private var categoryViewModel: HomeViewModel?
    @State private var currentSwipeOffset: CGFloat = 0
    @State private var isLoading = true
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if let categoryViewModel = categoryViewModel {
                if !categoryViewModel.hasPhotos {
                    ContentUnavailableView(
                        "사진 없음",
                        systemImage: category.icon,
                        description: Text("이 카테고리에 해당하는 사진이 없습니다")
                    )
                } else if categoryViewModel.isCompleted {
                    completionView
                } else {
                    cardStackView(viewModel: categoryViewModel)
                }
            }
        }
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let categoryViewModel = categoryViewModel, categoryViewModel.hasPhotos {
                ToolbarItem(placement: .topBarTrailing) {
                    Text(categoryViewModel.progressText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task {
            let photos = await viewModel.filterPhotos(for: category)
            
            // HomeViewModel 생성하되, 특정 사진들만 사용
            let vm = HomeViewModel(
                photoService: photoService,
                decisionManager: decisionManager
            )
            vm.setFilteredPhotos(photos)
            
            // 앨범 정보도 로드
            await vm.loadAlbums()
            
            categoryViewModel = vm
            isLoading = false
        }
        .sheet(
            isPresented: Binding(
                get: { categoryViewModel?.showMoveToAlbumSheet ?? false },
                set: { if let vm = categoryViewModel { vm.showMoveToAlbumSheet = $0 } }
            ),
            onDismiss: {
                Task {
                    await categoryViewModel?.loadAlbums()
                }
            }
        ) {
            if let vm = categoryViewModel {
                MoveToAlbumSheet(viewModel: vm)
            }
        }
    }
    
    // MARK: - Card Stack View (HomeView와 동일)
    
    @ViewBuilder
    private func cardStackView(viewModel: HomeViewModel) -> some View {
        VStack(spacing: 0) {
            // 카드 스택 영역
            ZStack {
                Color(.systemGroupedBackground)
                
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
                            .id(viewModel.photoItems[index].id)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 20)
                            .zIndex(Double(viewModel.photoItems.count - index))
                            .scaleEffect(viewModel.scaleForCard(at: index))
                            .offset(y: viewModel.offsetForCard(at: index))
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            
            // 액션 바
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 0) {
                    Button {
                        currentSwipeOffset = 0
                        viewModel.undo()
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.title3)
                            Text("실행 취소")
                                .font(.caption2)
                        }
                        .foregroundStyle(viewModel.canUndo ? .blue : .secondary)
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(!viewModel.canUndo)
                    
                    Divider()
                        .frame(height: 40)
                    
                    Button {
                        viewModel.handleFavorite()
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.title3)
                            Text("즐겨찾기")
                                .font(.caption2)
                        }
                        .foregroundStyle(.yellow)
                        .frame(maxWidth: .infinity)
                    }
                    
                    Divider()
                        .frame(height: 40)
                    
                    Button {
                        viewModel.showMoveToAlbumSheet = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "folder.fill")
                                .font(.title3)
                            Text("폴더 이동")
                                .font(.caption2)
                        }
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 60)
                .background(Color(.systemBackground))
            }
            
            // 썸네일 영역
            VStack(spacing: 0) {
                Divider()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(viewModel.upcomingPhotos) { photoItem in
                            CategoryPhotoThumbnail(photoItem: photoItem)
                                .onTapGesture {
                                    viewModel.swapWithUpcomingPhoto(photoID: photoItem.id)
                                }
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity)
                }
                .frame(height: 100)
                .background(Color(.systemBackground))
            }
        }
    }
    
    @ViewBuilder
    private var completionView: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.green)
            
            Text("정리 완료!")
                .font(.title)
                .fontWeight(.bold)
            
            Text("\(category.title) 카테고리의\n모든 사진을 정리했습니다")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - Category Photo Thumbnail

private struct CategoryPhotoThumbnail: View {
    @Environment(PhotoLibraryService.self) private var photoService
    let photoItem: PhotoItem
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.3))
            }
        }
        .frame(width: 80, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(.separator).opacity(0.3), lineWidth: 1)
        )
        .onAppear {
            photoService.loadThumbnail(for: photoItem.asset, targetSize: CGSize(width: 160, height: 160)) { image in
                thumbnail = image
            }
        }
    }
}

#Preview {
    LibraryView()
        .environment(PhotoLibraryService())
        .environment(DecisionManager())
}
