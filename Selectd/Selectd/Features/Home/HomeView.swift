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
                    if let viewModel = viewModel, viewModel.hasPhotos, !viewModel.isCompleted {
                        Text(viewModel.progressText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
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
            .sheet(
                isPresented: Binding(
                    get: { viewModel?.showMoveToAlbumSheet ?? false },
                    set: { if let viewModel = viewModel { viewModel.showMoveToAlbumSheet = $0 } }
                ),
                onDismiss: {
                    Task {
                        await viewModel?.loadAlbums()
                    }
                }
            ) {
                if let viewModel = viewModel {
                    MoveToAlbumSheet(viewModel: viewModel)
                }
            }
        }
    }
    
    // MARK: - Content View
    
    @ViewBuilder
    private func contentView(viewModel: HomeViewModel) -> some View {
        ZStack {
            if viewModel.isAllReviewed {
                allReviewedView(viewModel: viewModel)
            } else if !viewModel.hasPhotos {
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
        VStack(spacing: 0) {
            // 카드 스택 영역
            ZStack {
                Color(.systemGroupedBackground)
                
                cardStackView(viewModel: viewModel)
            }
            .frame(maxHeight: .infinity)
            
            // 액션 바 (실행취소/즐겨찾기/폴더이동)
            VStack(spacing: 0) {
                Divider()
                actionBar(viewModel: viewModel)
                    .frame(height: 60)
                    .background(Color(.systemBackground))
            }
            
            // 썸네일 미리보기 영역 (하단)
            VStack(spacing: 0) {
                Divider()
                upcomingPhotosPreview(viewModel: viewModel)
                    .frame(height: 100)
                    .background(Color(.systemBackground))
            }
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
                    .padding(.horizontal, 16)
                    .padding(.vertical, 20)
                    .zIndex(Double(viewModel.photoItems.count - index))
                    .scaleEffect(viewModel.scaleForCard(at: index))
                    .offset(y: viewModel.offsetForCard(at: index))
                    .animation(.spring(response: 0.2, dampingFraction: 0.8), value: viewModel.currentCardIndex)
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
    
    // MARK: - Action Bar
    
    @ViewBuilder
    private func actionBar(viewModel: HomeViewModel) -> some View {
        HStack(spacing: 0) {
            // 실행 취소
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
            
            // 즐겨찾기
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
            
            // 폴더 이동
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
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }
    
    // MARK: - Upcoming Photos Preview
    
    @ViewBuilder
    private func upcomingPhotosPreview(viewModel: HomeViewModel) -> some View {
        let upcoming = viewModel.upcomingPhotos
        
        if upcoming.isEmpty {
            VStack {
                Text("다음 사진 없음")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 0) {
                Spacer()
                HStack(spacing: 12) {
                    ForEach(Array(upcoming.enumerated()), id: \.element.id) { index, photoItem in
                        UpcomingPhotoThumbnail(photoItem: photoItem, position: index + 1)
                            .onTapGesture {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    viewModel.swapWithUpcomingPhoto(photoID: photoItem.id)
                                }
                            }
                    }
                }
                Spacer()
            }
            .padding(.vertical, 12)
        }
    }
    
    // MARK: - Empty & Completion Views

    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 65))
                .foregroundStyle(.secondary)
            Text("사진이 없습니다")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func allReviewedView(viewModel: HomeViewModel) -> some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .fill(.blue.opacity(0.15))
                    .frame(width: 100, height: 100)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(.blue)
            }

            VStack(spacing: 8) {
                Text("이미 정리를 완료한 앨범입니다")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("\(viewModel.totalPhotosInAlbum)장의 사진을 모두 확인했어요\n다른 앨범을 선택해보세요")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            Spacer()
        }
        .padding()
    }
    
    @ViewBuilder
    private func completionView(viewModel: HomeViewModel) -> some View {
        VStack(spacing: 24) {
            Spacer()
            
            // 완료 아이콘
            ZStack {
                Circle()
                    .fill(.green.opacity(0.15))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 65))
                    .foregroundStyle(.green)
            }
            
            VStack(spacing: 8) {
                Text("모든 사진을 확인했습니다!")
                    .font(.title2)
                    .fontWeight(.bold)
                
                Text("다른 앨범을 선택하거나\n휴지통을 확인해보세요")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
            
            Spacer()
        }
        .padding()
    }
}

// MARK: - Move To Album Sheet

struct MoveToAlbumSheet: View {
    let viewModel: HomeViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var showingNewAlbumAlert = false
    @State private var newAlbumName = ""
    @State private var albumToDelete: PhotoAlbum?
    
    // 사용자 생성 앨범만 필터링 (스마트 앨범 제외)
    private var movableAlbums: [PhotoAlbum] {
        viewModel.albums.filter { $0.canMovePhotosTo }
    }
    
    var body: some View {
        NavigationStack {
            contentView
                .navigationTitle("폴더로 이동")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("취소") {
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .alert("새 앨범 만들기", isPresented: $showingNewAlbumAlert) {
            TextField("앨범 이름", text: $newAlbumName)
            Button("취소", role: .cancel) {
                newAlbumName = ""
            }
            Button("생성") {
                if !newAlbumName.isEmpty {
                    viewModel.createAlbumAndMove(albumTitle: newAlbumName)
                    newAlbumName = ""
                }
            }
        } message: {
            Text("사진을 저장할 새 앨범의 이름을 입력하세요")
        }
        .alert("앨범 삭제", isPresented: Binding(
            get: { albumToDelete != nil },
            set: { if !$0 { albumToDelete = nil } }
        )) {
            Button("취소", role: .cancel) {
                albumToDelete = nil
            }
            Button("삭제", role: .destructive) {
                if let album = albumToDelete {
                    viewModel.deleteAlbum(album)
                    albumToDelete = nil
                }
            }
        } message: {
            if let album = albumToDelete {
                Text("'\(album.title)' 앨범을 삭제하시겠습니까? 앨범 내 사진은 삭제되지 않습니다.")
            }
        }
    }
    
    @ViewBuilder
    private var contentView: some View {
        if movableAlbums.isEmpty {
            VStack(spacing: 20) {
                ContentUnavailableView(
                    "사용 가능한 앨범 없음",
                    systemImage: "folder.badge.plus",
                    description: Text("아래 버튼으로 새 앨범을 만들어주세요")
                )
                
                Button {
                    showingNewAlbumAlert = true
                } label: {
                    Label("새 앨범 만들기", systemImage: "folder.badge.plus")
                        .font(.headline)
                        .padding()
                        .frame(maxWidth: 200)
                        .background(Color.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        } else {
            List {
                ForEach(movableAlbums) { album in
                    Button {
                        viewModel.handleMoveToAlbum(album)
                        dismiss()
                    } label: {
                        HStack {
                            Image(systemName: "folder.fill")
                                .foregroundStyle(.orange)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(album.title)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                    
                                    if album.type == .sharedAlbum {
                                        Image(systemName: "person.2.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.blue)
                                    }
                                }
                                
                                Text("\(album.photoCount)장")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            if album.id == viewModel.selectedAlbum.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if album.canDelete {
                            Button(role: .destructive) {
                                albumToDelete = album
                            } label: {
                                Label("삭제", systemImage: "trash")
                            }
                        }
                    }
                }
                
                // 새 앨범 만들기 버튼
                Section {
                    Button {
                        showingNewAlbumAlert = true
                    } label: {
                        HStack {
                            Image(systemName: "folder.badge.plus")
                                .foregroundStyle(.blue)
                            Text("새 앨범 만들기")
                                .foregroundStyle(.blue)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Upcoming Photo Thumbnail View

private struct UpcomingPhotoThumbnail: View {
    @Environment(PhotoLibraryService.self) private var photoService
    
    let photoItem: PhotoItem
    let position: Int
    
    @State private var thumbnailImage: UIImage?
    
    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(.systemGray5))
                    .frame(width: 70, height: 70)
                
                if let image = thumbnailImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 70, height: 70)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                } else {
                    ProgressView()
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color(.separator), lineWidth: 0.5)
            )
            
            Text("+\(position)")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .task {
            await loadThumbnail()
        }
    }
    
    private func loadThumbnail() async {
        let targetSize = CGSize(width: 210, height: 210)
        photoService.loadThumbnail(for: photoItem.asset, targetSize: targetSize) { image in
            self.thumbnailImage = image
        }
    }
}

#Preview {
    HomeView()
        .environment(PhotoLibraryService())
        .environment(DecisionManager())
}
