import SwiftUI

struct PhotoRange {
    private(set) var start: Int
    let initial: Set<String>
    private var heldEdge: Int?

    init(start: Int, initial: Set<String>) {
        self.start = start
        self.initial = initial
    }

    mutating func resume(_ preview: Set<String>, in ids: [String], columns: Int, leading: Int, right: Bool) {
        guard initial.isEmpty, !preview.isEmpty, ids.indices.contains(start), columns > 0 else { return }
        let row = (start + leading) / columns * columns - leading
        let visible = ids[max(0, row)..<min(ids.count, row + columns)]
        guard let first = visible.firstIndex(where: preview.contains) else { return }
        let last = first + preview.count - 1
        guard last < visible.endIndex, visible[first...last].allSatisfy(preview.contains),
              (first - 1...last + 1).contains(start) else { return }
        heldEdge = right ? max(start, last) : min(start, first)
        start = right ? min(start, first) : max(start, last)
    }

    mutating func drag(through end: Int, in ids: [String]) -> Set<String> {
        // Keep the visible checks until the finger catches up, then allow backtracking.
        if let edge = heldEdge {
            if end != edge, (min(start, edge)...max(start, edge)).contains(end) {
                return selection(through: edge, in: ids)
            }
            heldEdge = nil
        }
        return selection(through: end, in: ids)
    }

    func selection(through end: Int, in ids: [String]) -> Set<String> {
        guard ids.indices.contains(start), ids.indices.contains(end) else { return initial }
        let span = ids[min(start, end)...max(start, end)]
        return initial.contains(ids[start]) ? initial.subtracting(span) : initial.union(span)
    }
}

struct PhotoRangeScroll {
    let viewport: CGRect
    let limits: ClosedRange<CGFloat>

    init(size: CGSize, insets: UIEdgeInsets, contentHeight: CGFloat) {
        viewport = CGRect(origin: .zero, size: size).inset(by: insets)
        limits = -insets.top...max(-insets.top, contentHeight - size.height + insets.bottom)
    }

    func speed(at y: CGFloat) -> CGFloat {
        let band = min(72, viewport.height / 5)
        guard band > 0 else { return 0 }
        let top = max(0, min(1, 1 - (y - viewport.minY) / band))
        let bottom = max(0, min(1, 1 - (viewport.maxY - y) / band))
        let depth = bottom - top
        return depth * (180 + 540 * abs(depth))
    }

    func offset(from current: CGFloat, fingerY: CGFloat, elapsed: TimeInterval) -> CGFloat {
        let velocity = speed(at: fingerY)
        guard velocity != 0 else { return current }
        let next = current + velocity * min(elapsed, 1.0 / 30)
        return min(limits.upperBound, max(limits.lowerBound, next))
    }
}

struct PhotoRangeGesture: UIGestureRecognizerRepresentable {
    let ids: [String]
    let pitch: CGFloat
    let columns: Int
    var leading = 0
    @Binding var selection: Set<String>
    let onTouch: () -> Void
    let onBegin: () -> Set<String>
    let onRelease: () -> Void

    final class Recognizer: UIPanGestureRecognizer {
        var release: (() -> Void)?

        override func reset() {
            super.reset()
            release?()
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var grid: PhotoRangeGesture
        private weak var scroll: UIScrollView?
        private weak var pan: UIPanGestureRecognizer?
        private var range: PhotoRange?
        private var last: Int?
        private var gridTop: CGFloat = 0
        private var finger: CGPoint = .zero
        private var displayLink: CADisplayLink?

        init(grid: PhotoRangeGesture) {
            self.grid = grid
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            grid.onTouch()
            var view = touch.view
            while let current = view, !(current is UIScrollView) { view = current.superview }
            scroll = view as? UIScrollView
            return true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: pan.view)
            let horizontal = abs(speed.x) > abs(speed.y)
            if !horizontal { grid.onRelease() }
            return horizontal
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other === scroll?.panGestureRecognizer
        }

        func begin(_ pan: UIPanGestureRecognizer, at point: CGPoint) {
            let translation = pan.translation(in: pan.view)
            let origin = CGPoint(x: point.x - translation.x, y: point.y - translation.y)
            guard let start = PhotoPinch.tile(at: origin, columns: grid.columns, pitch: grid.pitch,
                                              count: grid.ids.count, leading: grid.leading) else { return }
            var range = PhotoRange(start: start, initial: grid.selection)
            range.resume(grid.onBegin(), in: grid.ids, columns: grid.columns,
                         leading: grid.leading, right: pan.velocity(in: pan.view).x > 0)
            self.pan = pan
            self.range = range
            if let scroll { gridTop = pan.location(in: scroll).y - point.y }
            move(to: point)
        }

        func move(to point: CGPoint) {
            guard range != nil, let pan else { return }
            guard let scroll else {
                select(through: point)
                return
            }
            finger = CGPoint(x: point.x, y: pan.location(in: scroll).y - scroll.contentOffset.y)
            let track = geometry(scroll)
            updateSelection(offset: scroll.contentOffset.y, track: track)
            if track.speed(at: finger.y) == 0 {
                stopScrolling()
            } else if displayLink == nil {
                let link = CADisplayLink(target: self, selector: #selector(tick))
                link.add(to: .main, forMode: .common)
                displayLink = link
            }
        }

        private func geometry(_ scroll: UIScrollView) -> PhotoRangeScroll {
            PhotoRangeScroll(size: scroll.bounds.size, insets: scroll.adjustedContentInset,
                             contentHeight: scroll.contentSize.height)
        }

        @objc private func tick(_ link: CADisplayLink) {
            guard let scroll, scroll.window != nil, let pan, pan.state == .began || pan.state == .changed else {
                finish(cancelled: true)
                return
            }
            let track = geometry(scroll)
            let current = scroll.contentOffset
            let y = track.offset(from: current.y, fingerY: finger.y, elapsed: link.targetTimestamp - link.timestamp)
            guard y != current.y else {
                stopScrolling()
                return
            }
            scroll.setContentOffset(CGPoint(x: current.x, y: y), animated: false)
            updateSelection(offset: scroll.contentOffset.y, track: track)
        }

        private func updateSelection(offset: CGFloat, track: PhotoRangeScroll) {
            let y = min(track.viewport.maxY - 1, max(track.viewport.minY, finger.y))
            select(through: CGPoint(x: finger.x, y: y + offset - gridTop))
        }

        private func select(through point: CGPoint) {
            guard grid.pitch > 0, !grid.ids.isEmpty else { return }
            let column = max(0, min(grid.columns - 1, Int(point.x / grid.pitch)))
            let row = max(0, Int(point.y / grid.pitch))
            let end = min(grid.ids.count - 1, max(0, row * grid.columns + column - grid.leading))
            guard last != end, let selected = range?.drag(through: end, in: grid.ids) else { return }
            grid.selection = selected
            last = end
        }

        private func stopScrolling() {
            displayLink?.invalidate()
            displayLink = nil
        }

        func finish(cancelled: Bool) {
            stopScrolling()
            if cancelled, let range { grid.selection = range.initial }
            range = nil
            pan = nil
            last = nil
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(grid: self) }

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let pan = Recognizer()
        pan.release = { [weak coordinator = context.coordinator] in coordinator?.grid.onRelease() }
        pan.isEnabled = !ids.isEmpty
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: Recognizer, context: Context) {
        let coordinator = context.coordinator
        if coordinator.grid.ids != ids || coordinator.grid.pitch != pitch {
            coordinator.finish(cancelled: false)
        }
        coordinator.grid = self
        pan.isEnabled = !ids.isEmpty
    }

    func handleUIGestureRecognizerAction(_ pan: Recognizer, context: Context) {
        let coordinator = context.coordinator
        switch pan.state {
        case .began: coordinator.begin(pan, at: context.converter.localLocation)
        case .changed: coordinator.move(to: context.converter.localLocation)
        case .ended: coordinator.finish(cancelled: false)
        case .cancelled, .failed: coordinator.finish(cancelled: true)
        default: break
        }
    }
}
