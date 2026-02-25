//
//  TrashView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Photos
import SwiftUI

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
            .navigationTitle("tab.trash")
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
                }
                await viewModel?.loadTrashedPhotos()
            }
            .fullScreenCover(item: Binding(
                get: { viewModel?.selectedPhotoForViewing },
                set: { if let viewModel = viewModel { viewModel.selectedPhotoForViewing = $0 } }
            )) { photoItem in
                FullScreenPhotoViewer(photoItem: photoItem)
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
                .safeAreaPadding(.bottom, 70)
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
            Text("trash.empty")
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
                Text(viewModel.isAllSelected ? String(localized: "trash.deselectAll") : String(localized: "trash.selectAll"))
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
            Text(viewModel.isEditMode ? String(localized: "common.done") : String(localized: "common.select"))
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
                    Text("trash.restore")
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
                Task {
                    await viewModel.permanentlyDeleteSelected()
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.title3)
                    Text("common.delete")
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

// MARK: - Full Screen Photo Viewer

struct FullScreenPhotoViewer: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(\.dismiss) private var dismiss
    
    let photoItem: PhotoItem
    @State private var fullImage: UIImage?
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if let image = fullImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                scale = lastScale * value
                            }
                            .onEnded { _ in
                                lastScale = scale
                                if scale < 1.0 {
                                    withAnimation {
                                        scale = 1.0
                                        lastScale = 1.0
                                    }
                                }
                            }
                    )
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                offset = CGSize(
                                    width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                lastOffset = offset
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation {
                            if scale > 1.0 {
                                scale = 1.0
                                lastScale = 1.0
                                offset = .zero
                                lastOffset = .zero
                            } else {
                                scale = 2.0
                                lastScale = 2.0
                            }
                        }
                    }
            } else {
                ProgressView()
                    .tint(.white)
            }
            
            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .foregroundStyle(.white.opacity(0.8))
                            .padding()
                    }
                }
                Spacer()
            }
        }
        .task {
            await loadFullImage()
        }
    }
    
    private func loadFullImage() async {
        let targetSize = CGSize(width: 4000, height: 4000)
        photoService.loadFullSizeImage(for: photoItem.asset, targetSize: targetSize) { image in
            self.fullImage = image
        }
    }
}

#Preview {
    TrashView()
        .environment(PhotoLibraryService())
        .environment(DecisionManager())
        .environment(TrashManager())
}
