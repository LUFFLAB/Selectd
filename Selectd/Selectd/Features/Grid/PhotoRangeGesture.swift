import SwiftUI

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
    /// 줄 높이. 정사각형 칸이 아니면 따로 준다.
    let rowPitch: CGFloat
    let columns: Int
    @Binding var selection: Set<String>

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var grid: PhotoRangeGesture
        private weak var scroll: UIScrollView?
        private weak var pan: UIPanGestureRecognizer?
        private var range: CutSweep?
        private var last: Int?
        private var gridTop: CGFloat = 0
        private var finger: CGPoint = .zero
        private var displayLink: CADisplayLink?

        init(grid: PhotoRangeGesture) {
            self.grid = grid
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let current = view, !(current is UIScrollView) { view = current.superview }
            scroll = view as? UIScrollView
            return true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other === scroll?.panGestureRecognizer
        }

        func begin(_ pan: UIPanGestureRecognizer, at point: CGPoint) {
            let translation = pan.translation(in: pan.view)
            let origin = CGPoint(x: point.x - translation.x, y: point.y - translation.y)
            guard let start = index(at: origin) else { return }
            range = CutSweep(start: start, initial: grid.selection)
            self.pan = pan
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
            let end = index(at: point) ?? 0
            guard last != end, let selected = range?.marks(through: end, in: grid.ids) else { return }
            grid.selection = selected
            last = end
        }

        /// 줄 끝의 빈칸이나 격자 밖에 닿아도 가장 가까운 사진에 붙인다.
        private func index(at point: CGPoint) -> Int? {
            guard grid.pitch > 0, grid.rowPitch > 0, !grid.ids.isEmpty else { return nil }
            let column = max(0, min(grid.columns - 1, Int(point.x / grid.pitch)))
            let row = max(0, Int(point.y / grid.rowPitch))
            return min(grid.ids.count - 1, row * grid.columns + column)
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

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.isEnabled = !ids.isEmpty
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        let coordinator = context.coordinator
        if coordinator.grid.ids != ids || coordinator.grid.pitch != pitch || coordinator.grid.rowPitch != rowPitch {
            coordinator.finish(cancelled: false)
        }
        coordinator.grid = self
        pan.isEnabled = !ids.isEmpty
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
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
