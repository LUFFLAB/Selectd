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
    @Environment(DecisionManager.self) private var decisionManager
    
    @State private var photoItems: [PhotoItem] = []
    @State private var currentCardIndex: Int = 0
    
    private let cardStackCount = 3 // 동시에 보여줄 카드 개수
    
    var body: some View {
        NavigationStack {
            ZStack {
                if photoItems.isEmpty {
                    emptyStateView
                } else if currentCardIndex < photoItems.count {
                    cardStackView
                } else {
                    completionView
                }
            }
            .navigationTitle("사진 정리")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    progressText
                }
            }
            .task {
                await loadPhotos()
            }
        }
    }
    
    // MARK: - Card Stack View
    
    @ViewBuilder
    private var cardStackView: some View {
        ZStack {
            ForEach(visibleCardIndices, id: \.self) { index in
                PhotoCardView(
                    photoItem: photoItems[index],
                    onSwipeLeft: {
                        handleSwipeLeft(at: index)
                    },
                    onSwipeRight: {
                        handleSwipeRight(at: index)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 40)
                .zIndex(Double(photoItems.count - index))
                .scaleEffect(scaleForCard(at: index))
                .offset(y: offsetForCard(at: index))
            }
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
    private var completionView: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.green)
            Text("모든 사진을 확인했습니다!")
                .font(.title2)
                .fontWeight(.semibold)
            
            Button {
                resetAndReload()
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
    
    @ViewBuilder
    private var progressText: some View {
        if !photoItems.isEmpty {
            Text("\(currentCardIndex + 1) / \(photoItems.count)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
    
    // MARK: - Private Methods
    
    private var visibleCardIndices: [Int] {
        let start = currentCardIndex
        let end = min(start + cardStackCount, photoItems.count)
        return Array(start ..< end)
    }
    
    private func scaleForCard(at index: Int) -> CGFloat {
        let position = index - currentCardIndex
        return 1.0 - (CGFloat(position) * 0.05)
    }
    
    private func offsetForCard(at index: Int) -> CGFloat {
        let position = index - currentCardIndex
        return CGFloat(position) * 10
    }
    
    private func handleSwipeLeft(at index: Int) {
        let photoItem = photoItems[index]
        decisionManager.recordDecision(for: photoItem.id, decision: .pending)
        moveToNextCard()
    }
    
    private func handleSwipeRight(at index: Int) {
        let photoItem = photoItems[index]
        decisionManager.recordDecision(for: photoItem.id, decision: .trashed)
        moveToNextCard()
    }
    
    private func moveToNextCard() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            currentCardIndex += 1
            decisionManager.moveToNext()
        }
    }
    
    private func loadPhotos() async {
        await photoService.fetchPhotos()
        
        // PHAsset을 PhotoItem으로 변환
        photoItems = photoService.assets.map { asset in
            let decision = decisionManager.getDecision(for: asset.localIdentifier)
            return PhotoItem(asset: asset, decision: decision)
        }
        
        // 이미 결정된 사진은 건너뛰기
        currentCardIndex = decisionManager.currentIndex
    }
    
    private func resetAndReload() {
        currentCardIndex = 0
        decisionManager.resetAllDecisions()
        Task {
            await loadPhotos()
        }
    }
}

#Preview {
    HomeView()
        .environment(PhotoLibraryService())
        .environment(DecisionManager())
}
