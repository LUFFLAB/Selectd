import SwiftUI

struct UndoHandle: View {
    let photo: PhotoItem
    var batchSize: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                LibraryImage(asset: photo.asset, pixels: 104)
                    .frame(width: 30, height: 30)
                    .clipShape(.rect(cornerRadius: 9))
                    .id(photo.id)
                    .overlay(alignment: .bottomTrailing) {
                        if let batchSize {
                            Text(batchSize.formatted())
                                .font(.caption2.bold().monospacedDigit())
                                .foregroundStyle(.black)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(.white, in: Capsule())
                                .offset(x: 3, y: 3)
                        } else if let choice = SwipeAction.allCases.first(where: { $0.decision == photo.decision }) {
                            Image(systemName: choice.symbol)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 16, height: 16)
                                .background(choice == .later ? Color.gray : choice.color, in: Circle())
                                .overlay { Circle().strokeBorder(.white, lineWidth: 1) }
                                .offset(x: 3, y: 3)
                        }
                    }
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 16, weight: .bold))
            }
            .padding(.leading, 4)
            .padding(.trailing, 12)
            .frame(height: 38)
            .glassEffect(.regular.tint(Color.black.opacity(0.19)).interactive(), in: .capsule)
            .foregroundStyle(.white)
            .frame(minWidth: 88, minHeight: 56)
            .contentShape(Rectangle())
        }
        .environment(\.colorScheme, .dark)
        .buttonStyle(.plain)
        .accessibilityLabel("home.action.undo")
        .accessibilityValue(batchSize.map(photoCount) ?? photo.asset.displayDate)
    }
}

struct UndoPreview: View {
    let photo: PhotoItem
    let progress: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LibraryImage(asset: photo.asset, pixels: 390)
            .frame(width: 92, height: 113)
            .clipShape(.rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).strokeBorder(.white, lineWidth: 3)
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(progress == 1 ? Color.white : .black)
                    .frame(width: 41, height: 41)
                    .background(progress == 1 ? Color(red: 0, green: 0.5, blue: 0.44) : .white, in: .circle)
                    .overlay {
                        Circle().trim(from: 0, to: progress)
                            .stroke(progress == 1 ? .white : .black, lineWidth: 2)
                            .rotationEffect(.degrees(-90)).padding(3)
                    }
                    .offset(x: 12, y: 12)
            }
            .scaleEffect(reduceMotion ? 1 : 0.5 + 0.5 * progress, anchor: .bottom)
            .shadow(color: .black.opacity(0.3), radius: 9, y: 4)
            .accessibilityHidden(true)
    }
}

struct LastPhotoUndo: ViewModifier {
    let previous: PhotoItem?
    var back: (() -> Void)?
    let undo: () -> Void
    @GestureState private var pull: CGFloat = 0
    @AppStorage("haptic_enabled") private var hapticEnabled = true

    func body(content: Content) -> some View {
        let threshold: CGFloat = 72
        content
            .contentShape(Rectangle())
            .overlay {
                if let back {
                    GeometryReader { box in
                        Color.clear
                            .frame(width: box.size.width / 3)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: back)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 80)
                }
            }
            .overlay(alignment: .bottom) {
                if let previous {
                    UndoHandle(photo: previous, action: undo)
                        .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                        .opacity(pull == 0 ? 1 : 0)
                        .padding(.bottom, 16)
                    if pull > 0 {
                        UndoPreview(photo: previous, progress: min(pull / threshold, 1))
                            .padding(.bottom, 32)
                            .allowsHitTesting(false)
                    }
                }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .global)
                    .updating($pull) { value, state, _ in
                        let delta = value.translation
                        state = PhotoSwipe.direction(delta, ready: false, canUndo: true) == .undo ? delta.height : 0
                    }
                    .onEnded { value in
                        guard PhotoSwipe.release(value.translation, projected: value.predictedEndTranslation,
                                                 threshold: threshold, ready: false, canUndo: previous != nil) == .undo else { return }
                        undo()
                    },
                isEnabled: previous != nil
            )
            .sensoryFeedback(.impact(weight: .light), trigger: pull >= threshold) { _, reached in
                reached && hapticEnabled
            }
    }
}
