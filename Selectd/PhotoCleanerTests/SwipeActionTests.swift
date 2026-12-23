@testable import PhotoCleaner
import CoreGraphics
import Foundation
import SwiftUI
import Testing

@Suite("사진 정리 제스처")
@MainActor
struct SwipeActionTests {
    @Test("사진 수와 기기 폭이 달라도 보던 사진이 화면 가운데에 한 번만 나온다",
          arguments: [1, 2, 3, 5, 6, 10, 12, 15, 200])
    func centeredGrid(count: Int) {
        for viewport in [CGSize(width: 375, height: 395), CGSize(width: 402, height: 594),
                         CGSize(width: 440, height: 677), CGSize(width: 600, height: 720)] {
            let centerY = viewport.height / 2 + 31
            let grid = PhotoGridLayout(viewport: viewport, count: count, centerY: centerY)
            let items = grid.centered(Array(0..<count))
            #expect(items.sorted() == Array(0..<count))
            #expect(items[grid.before] == 0)
            let slot = grid.before + grid.leading
            let x = CGFloat(slot % grid.columns) * grid.pitch + grid.side / 2
            let y = CGFloat(slot / grid.columns) * grid.pitch + grid.side / 2
            let rows = (grid.leading + count + grid.columns - 1) / grid.columns
            let height = grid.top + CGFloat(rows) * grid.pitch - PhotoGridLayout.gap + grid.bottom
            let offset = grid.initialOffset
            #expect(offset <= height - viewport.height + 0.01)
            #expect(abs(x - viewport.width / 2) < 0.01)
            #expect(abs(grid.top + y - offset - centerY) < 0.01)
            #expect(PhotoPinch.tile(at: CGPoint(x: x, y: y), columns: grid.columns,
                                    pitch: grid.pitch, count: count, leading: grid.leading) == grid.before)
            if grid.leading > 0 {
                #expect(PhotoPinch.tile(at: .zero, columns: grid.columns,
                                        pitch: grid.pitch, count: count, leading: grid.leading) == nil)
            }
        }
    }

    @Test("오므릴 때 사진을 찌그러뜨리지 않고 원래 크기에서 정사각형으로 이어진다")
    func centerCrop() {
        let card = CGSize(width: 354, height: 656)
        let side = PhotoGridLayout.side(for: 402)
        for image in [CGSize(width: 900, height: 1600), CGSize(width: 1600, height: 900), CGSize(width: 500, height: 500)] {
            for fit in [false, true] {
                let start = PhotoGridLayout.crop(card, image: image, fit: fit, side: side, progress: 0)
                let middle = PhotoGridLayout.crop(card, image: image, fit: fit, side: side, progress: 0.5)
                let end = PhotoGridLayout.crop(card, image: image, fit: fit, side: side, progress: 1)
                #expect(start.size == card && start.scale == 1)
                #expect(end.size == CGSize(width: side, height: side))
                #expect(middle.size.width > side && middle.size.width < card.width)
                let x = card.width / image.width
                let y = card.height / image.height
                let pixels = min(image.width, image.height) * (fit ? min(x, y) : max(x, y)) * end.scale
                #expect(abs(pixels - side) < 0.01)
            }
        }
    }

    @Test("첫 장에서는 좌우 동작이 끝나고 오므리기를 보여 주고 위아래 동작과는 겹치지 않는다")
    func pinchPreviewOrder() throws {
        let delay = try #require(SwipePreview.pinchDelay(index: 0, completed: 0))
        #expect(delay > .milliseconds(390))
        #expect(SwipePreview.pinchDelay(index: 1, completed: 1) == nil)
        #expect(SwipePreview.pinchDelay(index: 2, completed: 2) == nil)
        #expect(SwipePreview.pinchDelay(index: 3, completed: 3) != nil)
        #expect(SwipePreview.pinchDelay(index: 0, completed: 3) != nil)
    }

    @Test("미리보기의 어느 시점에서 오므려도 보던 크기부터 이어진다",
          arguments: [0.09, 0.27, 0.48, 0.75, 0.97, 1.11])
    func continuePinch(elapsed: TimeInterval) {
        let start = PhotoPinch.preview(at: elapsed)
        let pinch = PhotoPinch.Direction.inward(startingAt: start)
        #expect(start > 0 && start <= PhotoPinch.previewProgress)
        #expect(pinch.progress(1) == start)
        #expect(pinch.progress(0.95) > start)
        #expect(pinch.progress(1.05) < start)
        #expect(pinch.progress(0.4) == 1)
    }

    @Test("미리보기만으로 선택 화면이 열리지 않고 이어서 오므린 만큼 반영한다")
    func pinchThreshold() {
        let held = PhotoPinch.preview(at: 0.5)
        let pinch = PhotoPinch.Direction.inward(startingAt: held)
        let fresh = PhotoPinch.Direction.inward(startingAt: 0)
        #expect(PhotoPinch.preview(at: 0) == 0)
        #expect(PhotoPinch.preview(at: 1.2) == 0)
        #expect(pinch.progress(1) < PhotoPinch.commitProgress)
        #expect(fresh.progress(0.9) < PhotoPinch.commitProgress)
        #expect(pinch.progress(0.9) > PhotoPinch.commitProgress)
        #expect(abs(pinch.progress(0.9) - fresh.progress(0.82 * 0.9)) < 0.0001)
    }

    @Test("오므리기와 벌리기를 구분하고 작은 움직임은 취소한다")
    func pinchDirections() {
        #expect(PhotoPinch.previewProgress > 0)
        #expect(PhotoPinch.previewProgress < PhotoPinch.commitProgress)
        #expect(PhotoPinch.Direction.inward(startingAt: 0).progress(1.3) == 0)
        #expect(PhotoPinch.Direction.outward.progress(0.7) == 0)
        #expect(PhotoPinch.Direction.inward(startingAt: 0).progress(0.92) < PhotoPinch.commitProgress)
        #expect(PhotoPinch.Direction.outward.progress(1.1) < PhotoPinch.commitProgress)
        #expect(PhotoPinch.Direction.inward(startingAt: 0).progress(0.4) == 1)
        #expect(PhotoPinch.Direction.outward.progress(2) == 1)
    }

    @Test("손가락 사이의 사진을 찾고 마지막 줄 빈칸에서는 열지 않는다")
    func pinchTile() {
        #expect(PhotoPinch.tile(at: CGPoint(x: 150, y: 365), columns: 3, pitch: 100, count: 11) == 10)
        #expect(PhotoPinch.tile(at: CGPoint(x: 280, y: 375), columns: 3, pitch: 100, count: 11) == nil)
        #expect(PhotoPinch.tile(at: CGPoint(x: 20, y: -2), columns: 3, pitch: 100, count: 11) == nil)
        #expect(PhotoPinch.tile(at: CGPoint(x: 400, y: 10), columns: 4, pitch: 100, count: 200) == nil)
        #expect(PhotoPinch.tile(at: CGPoint(x: 348, y: 4950), columns: 4, pitch: 100, count: 200) == 199)
    }

    @Test("첫 동작은 좌우로만 움직이고 결정 거리에 닿지 않는다", arguments: [300, 350, 560])
    func preview(width: CGFloat) {
        let threshold = SwipeAction.threshold(for: width)
        let size = CGSize(width: width, height: 600)
        let right = SwipePreview.horizontal.offset(in: size)
        let left = CGSize(width: -right.width, height: 0)
        #expect(left.width < 0 && left.width == -right.width)
        #expect(left.height == 0 && right.height == 0)
        #expect(SwipeAction.resolve(left, threshold: threshold) == nil)
        #expect(SwipeAction.resolve(right, threshold: threshold) == nil)
        #expect(SwipePreview.skip.offset(in: size).height < 0)
        #expect(SwipePreview.undo.offset(in: size).height > 0)
    }

    @Test("첫 세 장에서 좌우, 위, 아래를 차례로 보여 주고 이웃이 없으면 생략한다")
    func previewOrder() {
        #expect(SwipePreview.cue(index: 0, nextReady: true, previousReady: false) == .horizontal)
        #expect(SwipePreview.cue(index: 1, nextReady: true, previousReady: true) == .skip)
        #expect(SwipePreview.cue(index: 2, nextReady: false, previousReady: true) == .undo)
        #expect(SwipePreview.cue(index: 3, nextReady: true, previousReady: true) == nil)
        #expect(SwipePreview.cue(index: 0, nextReady: false, previousReady: true) == nil)
        #expect(SwipePreview.cue(index: 1, nextReady: false, previousReady: true) == nil)
        #expect(SwipePreview.cue(index: 2, nextReady: true, previousReady: false) == nil)
    }

    @Test("세로로 넘길 때 두 장이 붙어서 움직이고 다음 사진이 화면을 채운다", arguments: [-1, 1])
    func verticalPages(sign: Int) {
        let size = CGSize(width: 402, height: 874)
        let action: PhotoSwipe = sign < 0 ? .decide(.later) : .undo
        let depth = -sign
        let end = action.destination(size)
        #expect(end == CGSize(width: 0, height: size.height * CGFloat(sign)))
        for progress: CGFloat in [0, 0.1, 0.3, 0.61, 1] {
            let drag = action.displacement(CGSize(width: 8, height: end.height * progress))
            let front = PhotoSwipe.page(depth: 0, size: size, offset: drag)
            let neighbor = PhotoSwipe.page(depth: depth, size: size, offset: drag)
            #expect(front.position.width == 0 && neighbor.position.width == 0)
            if progress > 0 {
                #expect(abs(neighbor.position.height - front.position.height) == size.height)
            } else if depth > 0 {
                #expect(neighbor.position == .zero)
            }
            #expect(front.scale == 1 && neighbor.scale == 1)
            if progress == 1 { #expect(neighbor.position == .zero) }
        }
    }

    @Test("좌우로 밀면 앞 사진만 손을 따라 기울고 아래 사진은 제자리에서 커진다", arguments: [-1, 1])
    func horizontalPages(sign: Int) {
        let action: PhotoSwipe = sign < 0 ? .decide(.trash) : .decide(.keep)
        let delta = CGSize(width: sign * 120, height: 46 * sign)
        let size = CGSize(width: 340, height: 570)
        let offset = action.displacement(delta)
        #expect(PhotoSwipe.release(delta, projected: delta, threshold: 72, ready: true, canUndo: true) == action)
        #expect(offset.width == delta.width)
        #expect(offset.height * delta.height > 0 && abs(offset.height) < abs(delta.height))
        let front = PhotoSwipe.page(depth: 0, size: size, offset: offset)
        #expect(front.rotation * CGFloat(sign) > 0 && front.position == offset)
        #expect(front.scale < 1 && front.radius > 0)
        let next = PhotoSwipe.page(depth: 1, size: size, offset: offset)
        #expect(next.position == .zero && next.rotation == 0 && next.scale < 1)
        let previous = PhotoSwipe.page(depth: -1, size: size, offset: offset)
        #expect(previous.position.height == -size.height)
        for end in [CGSize.zero, action.destination(size, from: offset)] {
            let promoted = PhotoSwipe.page(depth: 1, size: size, offset: end)
            #expect(promoted.position == .zero && promoted.scale == 1)
            #expect(promoted.radius == 0 && promoted.rotation == 0)
        }
    }

    @Test("기울어진 모서리까지 화면 밖으로 빠져나간 뒤 사진을 바꾼다", arguments: [-1, 1])
    func exitClearsCorners(sign: Int) {
        let action: PhotoSwipe = sign < 0 ? .decide(.trash) : .decide(.keep)
        for size in [CGSize(width: 375, height: 812), CGSize(width: 430, height: 932), CGSize(width: 1024, height: 768)] {
            let end = action.destination(size)
            let card = PhotoSwipe.page(depth: 0, size: size, offset: end)
            let radians = abs(card.rotation) * .pi / 180
            let extent = (size.width * cos(radians) + size.height * sin(radians)) * card.scale / 2
            #expect(card.position.width * CGFloat(sign) - extent > size.width / 2)
        }
    }

    @Test("사진을 읽는 중에는 건너뛰기와 가능한 취소만 보여 준다")
    func availability() {
        let pull = CGSize(width: 7, height: 83)
        #expect(PhotoSwipe.direction(pull, ready: true, canUndo: false) == nil)
        #expect(PhotoSwipe.direction(pull, ready: false, canUndo: true) == .undo)
        #expect(PhotoSwipe.direction(CGSize(width: 4, height: -10), ready: false, canUndo: false) == .decide(.later))
        #expect(PhotoSwipe.direction(CGSize(width: -105, height: 1), ready: false, canUndo: true) == nil)
        #expect(PhotoSwipe.release(pull, projected: pull, threshold: 68, ready: true, canUndo: false) == nil)
    }

    @Test("위아래 방향을 미리 보여 주고 기준 거리를 넘긴 뒤에만 실행한다", arguments: [-1, 1])
    func vertical(sign: Int) {
        let intent: PhotoSwipe = sign < 0 ? .decide(.later) : .undo
        let move = CGSize(width: 8, height: 63 * sign)
        #expect(PhotoSwipe.direction(move, ready: true, canUndo: true) == intent)
        #expect(intent.displacement(move).width == 0)
        #expect(PhotoSwipe.release(move, projected: move, threshold: 64, ready: true, canUndo: true) == nil)
        let crossing = CGSize(width: 12, height: 64 * sign)
        #expect(PhotoSwipe.release(crossing, projected: crossing, threshold: 64, ready: true, canUndo: true) == intent)
        let flick = CGSize(width: 12, height: 160 * sign)
        #expect(PhotoSwipe.release(move, projected: flick, threshold: 64, ready: true, canUndo: true) == intent)
        let reverse = CGSize(width: 4, height: -160 * sign)
        #expect(PhotoSwipe.release(crossing, projected: reverse, threshold: 64, ready: true, canUndo: true) == nil)
    }

    @Test("대각선과 짧은 터치로는 아무것도 바꾸지 않는다")
    func cancelledMovement() {
        for delta in [CGSize(width: 90, height: -100), CGSize(width: -95, height: 100), .zero] {
            #expect(PhotoSwipe.direction(delta, ready: true, canUndo: true) == nil)
            #expect(PhotoSwipe.release(delta, projected: delta, threshold: 64, ready: true, canUndo: true) == nil)
        }
        let small = CGSize(width: -16, height: 0)
        let throwLeft = CGSize(width: -200, height: 0)
        #expect(PhotoSwipe.release(small, projected: throwLeft, threshold: 64, ready: true, canUndo: true) == nil)
    }

    @Test("기준 거리에서 주 방향으로 결정")
    func resolvesDominantDirection() {
        #expect(SwipeAction.resolve(CGSize(width: -80, height: -42), threshold: 80) == .trash)
        #expect(SwipeAction.resolve(CGSize(width: 80, height: 50), threshold: 80) == .keep)
        #expect(SwipeAction.resolve(CGSize(width: 41, height: -80), threshold: 80) == .later)
    }

    @Test("짧거나 아래 방향이거나 대각선인 경우 결정하지 않음")
    func ignoresAmbiguousSwipes() {
        #expect(SwipeAction.resolve(CGSize(width: 70, height: -79), threshold: 80) == nil)
        #expect(SwipeAction.resolve(CGSize(width: 90, height: 150), threshold: 80) == nil)
        #expect(SwipeAction.resolve(CGSize(width: 90, height: -90), threshold: 80) == nil)
    }

    @Test("짧아도 빠르게 놓으면 반영하고 방향이 다르거나 대각선이면 무시")
    func flicks() {
        let left = CGSize(width: -36, height: 6)
        func released(_ x: CGFloat, after drag: CGSize) -> PhotoSwipe? {
            PhotoSwipe.release(drag, projected: CGSize(width: x, height: 0), threshold: 80, ready: true, canUndo: false)
        }
        #expect(released(-235, after: left) == .decide(.trash))
        #expect(released(235, after: left) == nil)
        #expect(released(-36, after: left) == nil)
        #expect(released(235, after: CGSize(width: -98, height: 2)) == nil)
        #expect(SwipeAction.resolve(CGSize(width: -98, height: 92), threshold: 80) == nil)
        #expect(SwipeAction.resolve(CGSize(width: 91, height: 6), threshold: 80)?.decision == .kept)
        #expect(SwipeAction.resolve(CGSize(width: 0, height: -91), threshold: 80)?.decision == .later)
    }
}
