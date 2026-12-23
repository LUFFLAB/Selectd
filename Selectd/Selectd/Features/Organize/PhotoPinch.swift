import Photos
import SwiftUI

struct DeckOverview {
    let photos: () -> ReviewBatch?
    let focus: (String, ReviewBatch) -> Void
    let trash: (Set<String>, ReviewBatch) -> Void
}

struct PhotoPinch: UIGestureRecognizerRepresentable {
    static let commitProgress: CGFloat = 0.38
    static let previewProgress = Direction.inward(startingAt: 0).progress(0.82)

    static func preview(at elapsed: TimeInterval) -> CGFloat {
        let t = min(1, max(0, min(elapsed / 0.38, (1.13 - elapsed) / 0.44)))
        return previewProgress * t * t * (3 - 2 * t)
    }

    enum Direction {
        case inward(startingAt: CGFloat)
        case outward

        func progress(_ scale: CGFloat) -> CGFloat {
            switch self {
            case .inward(let start): min(1, max(0, start + (1 - scale) * (1 / 0.55 - start)))
            case .outward: min(1, max(0, (scale - 1) / 0.85))
            }
        }
    }

    let direction: Direction
    let enabled: Bool
    var contact: ((Int) -> Void)?
    let change: (CGPoint, CGFloat) -> Void
    let end: (Bool) -> Void

    final class Recognizer: UIPinchGestureRecognizer {
        var contact: ((Int) -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            contact?(numberOfTouches)
        }

        override func reset() {
            super.reset()
            contact?(0)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var anchor: CGPoint?
        var direction: Direction?

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let gesture = Recognizer()
        gesture.contact = contact
        gesture.isEnabled = enabled
        gesture.delegate = context.coordinator
        return gesture
    }

    func updateUIGestureRecognizer(_ gesture: Recognizer, context: Context) {
        gesture.contact = contact
        gesture.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ gesture: Recognizer, context: Context) {
        if gesture.state == .began { context.coordinator.direction = direction }
        guard let initial = context.coordinator.direction else { return }
        let progress = initial.progress(gesture.scale)
        switch gesture.state {
        case .began, .changed:
            let anchor = context.coordinator.anchor ?? context.converter.localLocation
            context.coordinator.anchor = anchor
            change(anchor, progress)
        case .ended, .cancelled, .failed:
            context.coordinator.direction = nil
            guard context.coordinator.anchor != nil else { return }
            context.coordinator.anchor = nil
            end(gesture.state == .ended && progress >= Self.commitProgress)
        default:
            break
        }
    }

    static func tile(at point: CGPoint, columns: Int, pitch: CGFloat, count: Int, leading: Int = 0) -> Int? {
        guard pitch > 0, columns > 0, point.x >= 0, point.y >= 0 else { return nil }
        let column = Int(point.x / pitch)
        let index = Int(point.y / pitch) * columns + column - leading
        return column < columns && index >= 0 && index < count ? index : nil
    }
}
