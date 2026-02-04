//
//  PhotoCardView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import SwiftUI
import Photos

struct PhotoCardView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    
    let photoItem: PhotoItem
    let onSwipeLeft: () -> Void
    let onSwipeRight: () -> Void
    
    @State private var offset: CGSize = .zero
    @State private var image: UIImage?
    @State private var isImageLoaded: Bool = false
    
    private let swipeThreshold: CGFloat = 100
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // 배경 카드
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
                } else {
                    ProgressView()
                }
                
                // 스와이프 방향 인디케이터
                swipeIndicatorOverlay
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .offset(offset)
            .rotationEffect(.degrees(Double(offset.width / 20)))
            .gesture(
                DragGesture()
                    .onChanged { gesture in
                        offset = gesture.translation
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
    
    // MARK: - Swipe Indicator Overlay
    
    @ViewBuilder
    private var swipeIndicatorOverlay: some View {
        ZStack {
            // 왼쪽 스와이프: 보류 (노란색)
            if offset.width < -20 {
                VStack {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 60))
                        .foregroundStyle(.yellow)
                    Text("보류")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.yellow)
                }
                .opacity(min(Double(-offset.width) / swipeThreshold, 1.0))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, 40)
            }
            
            // 오른쪽 스와이프: 임시 삭제 (빨간색)
            if offset.width > 20 {
                VStack {
                    Image(systemName: "trash")
                        .font(.system(size: 60))
                        .foregroundStyle(.red)
                    Text("삭제")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.red)
                }
                .opacity(min(Double(offset.width) / swipeThreshold, 1.0))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, 40)
            }
        }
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
                // 애니메이션 완료 후 콜백 실행
                if swipeDistance > 0 {
                    onSwipeRight() // 임시 삭제
                } else {
                    onSwipeLeft() // 보류
                }
            }
        } else {
            // 스와이프 취소 - 원위치
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                offset = .zero
            }
        }
    }
    
    private func loadImage(size: CGSize) async {
        // iOS 26에서는 고정 스케일 대신 적응형 크기 사용
        let scale: CGFloat = 3.0 // 고해상도 디스플레이 기준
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
            decision: .pending
        ),
        onSwipeLeft: { print("Swiped Left") },
        onSwipeRight: { print("Swiped Right") }
    )
    .environment(PhotoLibraryService())
    .frame(height: 600)
    .padding()
}
