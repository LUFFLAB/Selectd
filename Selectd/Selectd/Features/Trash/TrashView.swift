//
//  TrashView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Photos
import SwiftUI

/// 임시 삭제된 사진을 관리하는 뷰
struct TrashView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(DecisionManager.self) private var decisionManager
    @Environment(TrashManager.self) private var trashManager
    
    @State private var trashedPhotoItems: [PhotoItem] = []
    @State private var selectedAssetIDs: Set<String> = []
    @State private var isEditMode: Bool = false
    @State private var showDeleteConfirmation: Bool = false
    @State private var showDeleteResult: Bool = false
    @State private var deleteMessage: String = ""
    
    private let columns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]
    
    var body: some View {
        NavigationStack {
            ZStack {
                if trashedPhotoItems.isEmpty {
                    emptyStateView
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(trashedPhotoItems) { photoItem in
                                TrashedPhotoCell(
                                    photoItem: photoItem,
                                    isSelected: selectedAssetIDs.contains(photoItem.id),
                                    isEditMode: isEditMode
                                )
                                .onTapGesture {
                                    handlePhotoTap(photoItem)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("임시 삭제")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !trashedPhotoItems.isEmpty {
                        selectAllButton
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    if !trashedPhotoItems.isEmpty {
                        editButton
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isEditMode && !selectedAssetIDs.isEmpty {
                    actionButtonsBar
                }
            }
            .task {
                await loadTrashedPhotos()
            }
            .alert("사진 삭제", isPresented: $showDeleteConfirmation) {
                Button("취소", role: .cancel) {}
                Button("영구 삭제", role: .destructive) {
                    Task {
                        await permanentlyDeleteSelected()
                    }
                }
            } message: {
                Text("\(selectedAssetIDs.count)장의 사진을 영구적으로 삭제하시겠습니까? 이 작업은 되돌릴 수 없습니다.")
            }
            .alert("완료", isPresented: $showDeleteResult) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(deleteMessage)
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
    private var selectAllButton: some View {
        if isEditMode {
            Button {
                toggleSelectAll()
            } label: {
                Text(selectedAssetIDs.count == trashedPhotoItems.count ? "전체 해제" : "전체 선택")
            }
        }
    }
    
    @ViewBuilder
    private var editButton: some View {
        Button {
            withAnimation {
                isEditMode.toggle()
                if !isEditMode {
                    selectedAssetIDs.removeAll()
                }
            }
        } label: {
            Text(isEditMode ? "완료" : "선택")
        }
    }
    
    // MARK: - Action Buttons Bar
    
    @ViewBuilder
    private var actionButtonsBar: some View {
        HStack(spacing: 20) {
            Button {
                restoreSelected()
            } label: {
                Label("복구", systemImage: "arrow.uturn.backward")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            
            Button {
                showDeleteConfirmation = true
            } label: {
                Label("영구 삭제", systemImage: "trash")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.red)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .shadow(radius: 8)
    }
    
    // MARK: - Private Methods
    
    private func handlePhotoTap(_ photoItem: PhotoItem) {
        guard isEditMode else { return }
        
        withAnimation {
            if selectedAssetIDs.contains(photoItem.id) {
                selectedAssetIDs.remove(photoItem.id)
            } else {
                selectedAssetIDs.insert(photoItem.id)
            }
        }
    }
    
    private func toggleSelectAll() {
        withAnimation {
            if selectedAssetIDs.count == trashedPhotoItems.count {
                selectedAssetIDs.removeAll()
            } else {
                selectedAssetIDs = Set(trashedPhotoItems.map { $0.id })
            }
        }
    }
    
    private func restoreSelected() {
        decisionManager.batchRestore(assetIDs: Array(selectedAssetIDs))
        
        withAnimation {
            trashedPhotoItems.removeAll { selectedAssetIDs.contains($0.id) }
            selectedAssetIDs.removeAll()
            isEditMode = false
        }
    }
    
    private func permanentlyDeleteSelected() async {
        let assetsToDelete = photoService.fetchAssets(by: Array(selectedAssetIDs))
        
        let result = await trashManager.permanentlyDelete(assets: assetsToDelete)
        
        switch result {
        case .success(let count):
            // 결정 상태에서 제거
            decisionManager.removeDecisions(for: Array(selectedAssetIDs))
            
            // UI에서 제거
            withAnimation {
                trashedPhotoItems.removeAll { selectedAssetIDs.contains($0.id) }
                selectedAssetIDs.removeAll()
                isEditMode = false
            }
            
            deleteMessage = "\(count)장의 사진이 영구적으로 삭제되었습니다."
            showDeleteResult = true
            
        case .failure(let error):
            deleteMessage = "삭제 중 오류가 발생했습니다: \(error.localizedDescription)"
            showDeleteResult = true
        }
    }
    
    private func loadTrashedPhotos() async {
        let trashedIDs = decisionManager.getTrashedAssetIDs()
        let assets = photoService.fetchAssets(by: trashedIDs)
        
        trashedPhotoItems = assets.map { asset in
            PhotoItem(asset: asset, decision: .trashed)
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
