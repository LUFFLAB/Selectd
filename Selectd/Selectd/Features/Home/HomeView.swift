import MapKit
import Photos
import StoreKit
import SwiftUI

struct HomeView: View {
    let session: ReviewSession

    @Environment(PhotoLibraryService.self) private var photoService
    @Environment(DecisionManager.self) private var decisionManager
    @Environment(ReviewRequestManager.self) private var reviewManager
    @Environment(\.requestReview) private var requestReview
    @Environment(\.dismiss) private var dismiss
    @AppStorage("active_moment") private var activeMoment = ""

    @State private var viewModel: HomeViewModel?
    @State private var albumPhoto: PhotoItem?
    @State private var previousMoment: String?

    var body: some View {
        Group {
            if let model = viewModel {
                Group {
                    if model.current != nil {
                        PrintDeck(model: model, file: { albumPhoto = $0 }, close: { dismiss() },
                                  canPreview: albumPhoto == nil && model.errorMessage == nil,
                                  actions: EmptyView())
                    } else {
                        completion(model)
                    }
                }
                .disabled(model.isBusy || albumPhoto != nil)
                .sheet(item: $albumPhoto, onDismiss: requestReviewIfNeeded) { photo in
                    AlbumPickerSheet(assets: [photo.asset]) { addition in
                        model.didAddToAlbums(addition)
                    }
                }
                .onChange(of: model.currentCardIndex) { _, index in
                    guard let id = model.momentID else { return }
                    if previousMoment == nil { previousMoment = activeMoment }
                    activeMoment = index == 0 ? (previousMoment ?? "") : id
                }
                .alert(Text("actionFailed", tableName: "Swipe"), isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { if !$0 { model.errorMessage = nil } }
                )) {
                    Button("common.done", role: .cancel) {}
                } message: {
                    Text(model.errorMessage ?? "")
                }
            } else {
                Color.black.ignoresSafeArea()
            }
        }
        .task {
            guard viewModel == nil else { return }
            let model = HomeViewModel(photoService: photoService, decisionManager: decisionManager, reviewManager: reviewManager)
            model.open(session)
            viewModel = model
        }
        .onChange(of: viewModel?.isCompleted) {
            if albumPhoto == nil { requestReviewIfNeeded() }
        }
    }

    private func requestReviewIfNeeded() {
        guard viewModel?.isCompleted == true, reviewManager.shouldRequestReview else { return }
        requestReview()
        reviewManager.didRequestReview()
    }

    private func completion(_ model: HomeViewModel) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 58)).foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("sort.finished").font(.title2.bold())
            HStack(spacing: 28) {
                ForEach(SwipeAction.allCases, id: \.self) { action in
                    let count = model.reviewedCount(action.decision)
                    if count > 0 {
                        Label(count.formatted(), systemImage: action.symbol)
                            .accessibilityLabel(action.title)
                            .accessibilityValue(photoCount(count))
                    }
                }
            }
            .font(.headline.monospacedDigit())
            Button { dismiss() } label: {
                Text("common.done").frame(minWidth: 104)
            }
            .buttonStyle(ActionButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas.ignoresSafeArea())
        .modifier(LastPhotoUndo(previous: model.previous, back: model.canGoBack ? { model.browse(forward: false) } : nil) {
            model.undo()
        })
    }
}

struct PhotoStrip: View {
    let model: HomeViewModel
    let current: PhotoItem

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(model.remaining) { photo in
                    let isCurrent = photo.id == current.id
                    Button {
                        model.show(photo.id)
                    } label: {
                        LibraryImage(asset: photo.asset, pixels: 150)
                            .frame(width: 38, height: 42)
                            .clipShape(.rect(cornerRadius: 8))
                            .padding(3)
                            .overlay {
                                if isCurrent {
                                    RoundedRectangle(cornerRadius: 11).strokeBorder(.white, lineWidth: 2)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .allowsHitTesting(!isCurrent)
                    .accessibilityHidden(isCurrent)
                    .accessibilityLabel(Text("showPhoto", tableName: "Swipe"))
                    .accessibilityValue(photo.asset.displayDate)
                }
            }
            .padding(.horizontal, 12)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
        .frame(height: 48)
    }
}

struct PhotoDetails: View {
    let asset: PHAsset
    @State private var city: String?

    var body: some View {
        HStack {
            Text(asset.displayDate)
            if let city { Label(city, systemImage: "mappin") }
        }
        .font(.subheadline.weight(.medium))
        .lineLimit(1)
        .shadow(radius: 4)
        .task(id: asset.localIdentifier) {
            city = nil
            guard let location = asset.location, let request = MKReverseGeocodingRequest(location: location) else { return }
            let places = try? await request.mapItems
            if !Task.isCancelled { city = places?.first?.addressRepresentations?.cityName }
        }
    }
}
