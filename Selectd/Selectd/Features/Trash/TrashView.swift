//
//  TrashView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import SwiftUI
import Photos

/// 임시 삭제된 사진을 관리하는 뷰 (MVVM + UX 개선)
struct TrashView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(DecisionManager.self) private var decisionManager
    @Environment(TrashManager.self) private var trashManager
    
    @State private var viewModel: TrashViewModel?
    
    private let columns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]
    
    var body: some View {
        NavigationStack {
            Group {
                if let viewModel = viewModel {
                    contentView(viewModel: viewModel)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("임시 삭제")
            .toolbar {
                if let viewModel = viewModel, viewModel.hasPhotos {
                    ToolbarItem(placement: .topBarLeading) {
                        selectAllButton(viewModel: viewModel)
                    }
                    
                    ToolbarItem(placement: .topBarTrailing) {
                        editButton(viewModel: viewModel)
                    }
                }
            }
            .toolbar(viewModel?.isEditMode == true ? .hidden : .visible, for: .tabBar)
            .task {
                if viewModel == nil {
                    viewModel = TrashViewModel(
                        photoService: photoService,
                        decisionManager: decisionManager,
                        trashManager: trashManager
                    )
                    await viewModel?.loadTrashedPhotos()
                }
            }
            .alert("사진 삭제", isPresented: Binding(
                get: { viewModel?.showDeleteConfirmation ?? false },
                set: { viewModel?.showDeleteConfirmation = $0 }
            )) {
                Button("취소", role: .cancel) { }
                Button("영구 삭제", role: .destructive) {
                    Task {
                        await viewModel?.permanentlyDeleteSelected()
                    }
                }
            } message: {
                if let count = viewModel?.selectedCount {
                    Text("\(count)장의 사진을 영구적으로 삭제하시겠습니까? 이 작업은 되돌릴 수 없습니다.")
                }
            }
            .alert("완료", isPresented: Binding(
                get: { viewModel?.showDeleteResult ?? false },
                set: { viewModel?.showDeleteResult = $0 }
            )) {
                Button("확인", role: .cancel) { }
            } message: {
                Text(viewModel?.deleteMessage ?? "")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let viewModel = viewModel, viewModel.isEditMode && viewModel.hasSelection {
                customToolbar(viewModel: viewModel)
            }
        }
    }
    
    // MARK: - Content View
    
    @ViewBuilder
    private func contentView(viewModel: TrashViewModel) -> some View {
        if !viewModel.hasPhotos {
            emptyStateView
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(viewModel.trashedPhotoItems) { photoItem in
                        TrashedPhotoCell(
                            photoItem: photoItem,
                            isSelected: viewModel.selectedAssetIDs.contains(photoItem.id),
                            isEditMode: viewModel.isEditMode
                        )
                        .onTapGesture {
                            viewModel.handlePhotoTap(photoItem)
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Empty State
    
    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "trash")
                .font(.system(size: 80))
                .foregroundStyle(.secondary)
            Text("임시 삭제된 사진이 없습니다")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
    
    // MARK: - Toolbar Buttons
    
    @ViewBuilder
    private func selectAllButton(viewModel: TrashViewModel) -> some View {
        if viewModel.isEditMode {
            Button {
                withAnimation {
                    viewModel.toggleSelectAll()
                }
            } label: {
                Text(viewModel.isAllSelected ? "전체 해제" : "전체 선택")
            }
        }
    }
    
    @ViewBuilder
    private func editButton(viewModel: TrashViewModel) -> some View {
        Button {
            withAnimation {
                viewModel.toggleEditMode()
            }
        } label: {
            Text(viewModel.isEditMode ? "완료" : "선택")
        }
    }
    
    // MARK: - Custom Toolbar (Apple Photos Style)
    
    @ViewBuilder
    private func customToolbar(viewModel: TrashViewModel) -> some View {
        HStack(spacing: 0) {
            // 복구 버튼
            Button {
                withAnimation {
                    viewModel.restoreSelected()
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.title3)
                    Text("복구")
                        .font(.caption)
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(.blue)
            }
            
            // 중앙 텍스트
            Text(viewModel.selectionText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            
            // 삭제 버튼
            Button {
                viewModel.requestDelete()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.title3)
                    Text("삭제")
                        .font(.caption)
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 12)
        .background(Color(.systemBackground))
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

// MARK: - Trashed Photo Cell

struct TrashedPhotoCell: View {
    @Environment(PhotoLibraryService.self) private var photoService
    
    let photoItem: PhotoItem
    let isSelected: Bool
    let isEditMode: Bool
    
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
                    
                    ProgressView()
                }
                
                // 선택 오버레이
                if isEditMode {
                    ZStack {
                        Color.black.opacity(isSelected ? 0.3 : 0)
                        
                        VStack {
                            HStack {
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title2)
                                    .foregroundStyle(isSelected ? .blue : .white)
                                    .padding(8)
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
        .aspectRatio(1, contentMode: .fill)
        .onAppear {
            photoService.loadThumbnail(for: photoItem.asset) { image in
                thumbnail = image
            }
        }
    }
}

#Preview {
    TrashView()
        .environment(PhotoLibraryService())
        .environment(DecisionManager())
        .environment(TrashManager())
}
