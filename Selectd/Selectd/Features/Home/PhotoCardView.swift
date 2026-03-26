//
//  PhotoCardView.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import MapKit
import Photos
import SwiftUI

struct PhotoCardView: View {
    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    
    let photoItem: PhotoItem
    let onSwipeLeft: () -> Void
    let onSwipeRight: () -> Void
    let swipeOffset: CGFloat
    let onSwipeChanged: (CGFloat) -> Void
    
    @State private var offset: CGSize = .zero
    @State private var image: UIImage?
    @State private var isImageLoaded: Bool = false
    @State private var locationName: String = .init(localized: "photo.location.none")
    @State private var imageRequestID: PHImageRequestID?
    @State private var hasTriggeredHaptic: Bool = false
    @AppStorage("haptic_enabled") private var hapticEnabled: Bool = true

    private let swipeThreshold: CGFloat = 100
    
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // 메타데이터 영역 (상단으로 이동)
                photoMetadataView
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color(.systemBackground).opacity(0.95))
                
                ZStack {
                    // 카드 배경
                    Color(.systemBackground)
                    
                    if let image = image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(8)
                    }
                    
                    if swipeOffset != 0 {
                        Rectangle()
                            .fill(swipeOverlayColor)
                            .opacity(swipeOverlayOpacity)
                    }
                    
                    if !isImageLoaded {
                        ProgressView()
                    }
                    
                    // 스와이프 방향에 따른 symbol
                    swipeIndicator
                }
                .frame(maxHeight: .infinity)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(swipeBorderColor != .clear ? swipeBorderColor : Color(.separator).opacity(0.3), lineWidth: swipeBorderColor != .clear ? swipeBorderWidth : 0.5)
            )
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(.systemBackground))
            )
            .shadow(color: colorScheme == .dark ? .accentColor.opacity(0.15) : .black.opacity(0.1), radius: 4)
            .sensoryFeedback(.impact(weight: .medium), trigger: hasTriggeredHaptic) { _, new in
                new == true && hapticEnabled
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .offset(offset)
            .rotationEffect(.degrees(Double(offset.width / 20)))
            .gesture(
                DragGesture()
                    .onChanged { gesture in
                        offset = gesture.translation
                        onSwipeChanged(gesture.translation.width)
                        updateHapticTrigger(translationWidth: gesture.translation.width)
                    }
                    .onEnded { gesture in
                        hasTriggeredHaptic = false
                        handleSwipeEnd(translation: gesture.translation, geometry: geometry)
                    }
            )
            .task {
                async let imgLoad: () = loadImage(size: geometry.size)
                async let locLoad: () = loadLocationName()
                _ = await (imgLoad, locLoad)
            }
            .onDisappear {
                if let id = imageRequestID, !isImageLoaded {
                    photoService.cancelImageRequest(id)
                }
            }
        }
    }
    
    // MARK: - Photo Metadata View
    
    @ViewBuilder
    private var photoMetadataView: some View {
        PhotoMetadataView(
            fileSizeText: formatFileSize(),
            locationText: locationName,
            dateText: creationDateText
        )
    }
    
    // MARK: - Swipe Indicator
    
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
        return min(progress * 0.1, 0.1)
    }
    
    private var swipeIndicatorOpacity: Double {
        let progress = abs(swipeOffset) / swipeThreshold
        return min(progress, 1.0)
    }
    
    private var swipeBorderColor: Color {
        guard swipeOffset != 0 else { return .clear }
        return swipeOffset < 0 ? .green : .red
    }
    
    private var swipeBorderWidth: CGFloat {
        let progress = abs(swipeOffset) / swipeThreshold
        return min(progress * 4, 4) // 최대 4pt
    }

    private var creationDateText: String? {
        guard let creationDate = photoItem.asset.creationDate else { return nil }
        return formatDate(creationDate)
    }
    
    // MARK: - Private Methods
    
    private func updateHapticTrigger(translationWidth: CGFloat) {
        let crossedThreshold = abs(translationWidth) >= swipeThreshold
        if crossedThreshold, !hasTriggeredHaptic {
            hasTriggeredHaptic = true
        } else if !crossedThreshold, hasTriggeredHaptic {
            hasTriggeredHaptic = false
        }
    }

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
    
    // MARK: - Formatting Helpers
    
    private func formatFileSize() -> String {
        guard let resources = PHAssetResource.assetResources(for: photoItem.asset).first,
              let fileSize = resources.value(forKey: "fileSize") as? Int64
        else {
            return String(localized: "common.unknown")
        }
        
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: fileSize)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter.string(from: date)
    }
    
    private func loadLocationName() async {
        guard let location = photoItem.asset.location else {
            locationName = String(localized: "photo.location.none")
            return
        }
        guard let request = MKReverseGeocodingRequest(location: location) else { return }

        do {
            let mapItems = try await request.mapItems
            guard let mapItem = mapItems.first else {
                locationName = String(localized: "photo.location.none")
                return
            }
            let addressRepresentations = mapItem.addressRepresentations

            // 1. POI
            if let name = mapItem.name, !name.isEmpty {
                locationName = name
            }
            // 2. 도시명
            else if let cityName = addressRepresentations?.cityName {
                locationName = cityName
            }
            // 3. 도시명 + 지역
            else if let cityWithContext = addressRepresentations?.cityWithContext(.automatic) {
                locationName = cityWithContext
            }
            // 4. 국가/지역명
            else if let regionName = addressRepresentations?.regionName {
                locationName = regionName
            } else {
                locationName = String(localized: "photo.location.none")
            }
        } catch {
            // 실패시 위치없음 처리
            locationName = String(localized: "photo.location.none")
        }
    }
    
    private func loadImage(size: CGSize) async {
        let targetSize = CGSize(width: size.width * displayScale, height: size.height * displayScale)

        imageRequestID = photoService.loadCardImage(for: photoItem.asset, targetSize: targetSize) { loadedImage, _ in
            if let loadedImage {
                self.image = loadedImage
                self.isImageLoaded = true
            }
        }
    }
}

private struct PhotoMetadataView: View {
    let fileSizeText: String
    let locationText: String
    let dateText: String?

    var body: some View {
        HStack(spacing: 12) {
            if let dateText {
                Label {
                    Text(dateText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "calendar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()

            Label {
                Text(locationText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } icon: {
                Image(systemName: "location.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Label {
                Text(fileSizeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: "doc")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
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
