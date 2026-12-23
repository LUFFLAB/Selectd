import SwiftUI

enum SwipePreview: Int {
    case horizontal = 1, skip, undo

    static func cue(index: Int, nextReady: Bool, previousReady: Bool) -> Self? {
        guard let cue = Self(rawValue: index + 1) else { return nil }
        return (cue == .undo ? previousReady : nextReady) ? cue : nil
    }

    static func pinchDelay(index: Int, completed: Int) -> Duration? {
        if index == 0 && completed == 0 { return .milliseconds(940) }
        guard index >= Self.undo.rawValue || completed > index else { return nil }
        return .milliseconds(720)
    }

    func offset(in size: CGSize) -> CGSize {
        let threshold = SwipeAction.threshold(for: size.width)
        switch self {
        case .horizontal: return CGSize(width: threshold * 0.57, height: 0)
        case .skip, .undo:
            let lift = min(threshold * 0.94, size.height * 0.14)
            return CGSize(width: 0, height: self == .skip ? -lift : lift)
        }
    }
}

struct FirstSwipePreview: ViewModifier {
    let photoID: String
    let index: Int
    let available: Bool
    let nextReady: Bool
    let previousReady: Bool
    let size: CGSize
    @Binding var offset: CGSize
    let previewPinch: (() async -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @AppStorage("swipe_preview_step") private var completed = 0
    @GestureState private var touching = false

    func body(content: Content) -> some View {
        let allowed = available && scene == .active && !voiceOver && !reduceMotion
        let candidate = SwipePreview.cue(index: index, nextReady: nextReady, previousReady: previousReady)
        let delay = SwipePreview.pinchDelay(index: index, completed: completed)
        let offerPinch = previewPinch != nil && delay != nil
        let ready = allowed && (candidate != nil || index >= SwipePreview.undo.rawValue || completed > index)
        let trigger = ready && !touching ? photoID : nil
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 0).updating($touching) { _, value, _ in value = true },
                isEnabled: ready && (touching || offerPinch || offset != .zero
                                    || (candidate?.rawValue ?? 0) > completed)
            )
            .task(id: trigger) {
                offset = .zero
                guard trigger != nil else { return }
                do {
                    if let candidate, candidate.rawValue > completed {
                        try await previewSwipe(candidate)
                    }
                    guard let previewPinch, let delay else { return }
                    try await Task.sleep(for: delay)
                    await previewPinch()
                } catch {
                    return
                }
            }
            .onDisappear { offset = .zero }
    }

    private func previewSwipe(_ candidate: SwipePreview) async throws {
        try await Task.sleep(for: .milliseconds(index == 0 ? 530 : 390))
        guard candidate.rawValue > completed else { return }
        completed = candidate.rawValue
        let shift = candidate.offset(in: size)
        if candidate == .horizontal {
            withAnimation(.smooth(duration: 0.36)) { offset.width = -shift.width }
            try await Task.sleep(for: .milliseconds(380))
        }
        withAnimation(.smooth(duration: candidate == .horizontal ? 0.56 : 0.34)) { offset = shift }
        try await Task.sleep(for: .milliseconds(560))
        withAnimation(.snappy(duration: 0.39)) { offset = .zero }
    }
}
