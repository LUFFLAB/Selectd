import SwiftUI

/// 컷 수와 화면에 맞춰 가장 크게 보이는 칸을 고른다. 30장도 스크롤 없이 한 화면에 놓는다.
struct SheetLayout: Equatable {
    let frames: [CGRect]

    init(count: Int, aspect: CGFloat, in size: CGSize, gap: CGFloat = 4) {
        guard count > 0, size.width > 0, size.height > 0 else {
            frames = []
            return
        }
        let aspect = max(0.4, min(2.4, aspect))
        var best = (width: CGFloat(0), columns: 1)
        for columns in 1...count {
            let rows = (count + columns - 1) / columns
            let width = min((size.width - gap * CGFloat(columns - 1)) / CGFloat(columns),
                            (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows) * aspect)
            if width > best.width { best = (width, columns) }
        }
        let cell = CGSize(width: best.width, height: best.width / aspect)
        let rows = (count + best.columns - 1) / best.columns
        let used = CGSize(width: CGFloat(best.columns) * (cell.width + gap) - gap,
                          height: CGFloat(rows) * (cell.height + gap) - gap)
        let origin = CGPoint(x: (size.width - used.width) / 2, y: (size.height - used.height) / 2)
        frames = (0..<count).map { index in
            CGRect(x: origin.x + CGFloat(index % best.columns) * (cell.width + gap),
                   y: origin.y + CGFloat(index / best.columns) * (cell.height + gap),
                   width: cell.width, height: cell.height)
        }
    }

    static func aspect(of shots: [Shot]) -> CGFloat {
        let sorted = shots.map(\.aspect).sorted()
        return sorted.isEmpty ? 0.75 : CGFloat(sorted[sorted.count / 2])
    }

    func index(at point: CGPoint) -> Int? { frames.firstIndex { $0.insetBy(dx: -2, dy: -2).contains(point) } }

    /// 칸 밖으로 나간 손가락도 가장 가까운 컷에 붙인다.
    func nearest(to point: CGPoint) -> Int? {
        index(at: point) ?? frames.indices.min { distance(point, $0) < distance(point, $1) }
    }

    private func distance(_ point: CGPoint, _ index: Int) -> CGFloat {
        hypot(point.x - frames[index].midX, point.y - frames[index].midY)
    }
}

/// 처음 쓸기 시작한 컷부터 손가락이 있는 컷까지. 표시된 컷에서 시작하면 지운다.
struct CutSweep {
    let start: Int
    let initial: Set<String>

    func marks(through end: Int, in ids: [String]) -> Set<String> {
        guard ids.indices.contains(start), ids.indices.contains(end) else { return initial }
        let span = ids[min(start, end)...max(start, end)]
        return initial.contains(ids[start]) ? initial.subtracting(span) : initial.union(span)
    }
}
