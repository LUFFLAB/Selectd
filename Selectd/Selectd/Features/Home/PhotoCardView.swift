//
//  PhotoCardView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Photos
import SwiftUI

/// Tinder 스타일의 사진 카드 (Apple Mail 스타일 인디케이터)
struct PhotoCardView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    
    let photoItem: PhotoItem
    let onSwipeLeft: () -> Void
    let onSwipeRight: () -> Void
    let swipeOffset: CGFloat
    let onSwipeChanged: (CGFloat) -> Void
    
    @State private var offset: CGSize = .zero
    @State private var image: UIImage?
    @State private var isImageLoaded: Bool = false
    
    private let swipeThreshold: CGFloat = 100
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // 카드 배경
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(.systemBackground))
                    .shadow(radius: 8)
                
                // 이미지
                if let image = image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                
                // 미묘한 색상 오버레이 (Apple Mail 스타일)
                if swipeOffset != 0 {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(swipeOverlayColor)
                        .opacity(swipeOverlayOpacity)
                }
                
                // 로딩 인디케이터
                if !isImageLoaded {
                    ProgressView()
                }
                
                // 스와이프 방향 아이콘 (카드 모서리)
                swipeIndicator
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .offset(offset)
            .rotationEffect(.degrees(Double(offset.width / 20)))
            .gesture(
                DragGesture()
                    .onChanged { gesture in
                        offset = gesture.translation
                        onSwipeChanged(gesture.translation.width)
                    }
                    .onEnded { gesture in
                        handleSwipeEnd(translation: gesture.translation, geometry: geometry)
                    }
            )
            .task {
                await loadImage(size: geometry.size)
            }
        }
    }
    
    // MARK: - Swipe Indicator (Top Center Icon)
    
    @ViewBuilder
    private var swipeIndicator: some View {
        if abs(swipeOffset) > 20 {
            VStack {
                HStack {
                    Spacer()
                    
                    if swipeOffset < 0 {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.green)
                            .padding(.top, 20)
                            .opacity(swipeIndicatorOpacity)
                    } else if swipeOffset > 0 {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.red)
                            .padding(.top, 20)
                            .opacity(swipeIndicatorOpacity)
                    }
                    
                    Spacer()
                }
                Spacer()
            }
        }
    }
    
    // MARK: - Computed Properties
    
    private var swipeOverlayColor: Color {
        if swipeOffset < 0 {
            return .green
        } else {
            return .red
        }
    }
    
    private var swipeOverlayOpacity: Double {
        let progress = abs(swipeOffset) / swipeThreshold
        return min(progress * 0.1, 0.1) // 최대 10% 투명도
    }
    
    private var swipeIndicatorOpacity: Double {
        let progress = abs(swipeOffset) / swipeThreshold
        return min(progress, 1.0)
    }
    
    // MARK: - Private Methods
    
    private func handleSwipeEnd(translation: CGSize, geometry: GeometryProxy) {
        let swipeDistance = translation.width
        
        if abs(swipeDistance) > swipeThreshold {
            // 스와이프 완료
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                // 화면 밖으로 날리기
                offset = CGSize(
                    width: swipeDistance > 0 ? geometry.size.width * 1.5 : -geometry.size.width * 1.5,
                    height: translation.height
                )
            } completion: {
                onSwipeChanged(0)
                if swipeDistance > 0 {
                    onSwipeRight() // 삭제
                } else {
                    onSwipeLeft() // 보관
                }
            }
        } else {
            // 스와이프 취소 - 원위치
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                offset = .zero
            }
            onSwipeChanged(0)
        }
    }
    
    private func loadImage(size: CGSize) async {
        let scale: CGFloat = 3.0
        let targetSize = CGSize(
            width: size.width * scale,
            height: size.height * scale
        )
        
        photoService.loadFullSizeImage(for: photoItem.asset, targetSize: targetSize) { loadedImage in
            self.image = loadedImage
            self.isImageLoaded = true
        }
    }
}

#Preview {
    PhotoCardView(
        photoItem: PhotoItem(
            asset: PHAsset(),
            decision: .undecided
        ),
        onSwipeLeft: { print("Swiped Left - Keep") },
        onSwipeRight: { print("Swiped Right - Trash") },
        swipeOffset: 0,
        onSwipeChanged: { offset in print("Offset: \(offset)") }
    )
    .environment(PhotoLibraryService())
    .frame(height: 600)
    .padding()
}
