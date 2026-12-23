import SwiftUI

/// 컷 수와 화면에 맞춰 가장 크게 보이는 칸을 고른다. 30장도 스크롤 없이 한 화면에 놓는다.
struct SheetLayout: Equatable {
    private(set) var cell = CGSize.zero
    private(set) var columns = 1

    init(count: Int, aspect: CGFloat, in size: CGSize, gap: CGFloat = 4) {
        guard count > 0, size.width > 0, size.height > 0 else { return }
        let aspect = max(0.4, min(2.4, aspect))
        for columns in 1...count {
            let rows = (count + columns - 1) / columns
            let width = min((size.width - gap * CGFloat(columns - 1)) / CGFloat(columns),
                            (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows) * aspect)
            if width > cell.width { (cell, self.columns) = (CGSize(width: width, height: width / aspect), columns) }
        }
    }

    static func aspect(of shots: [Shot]) -> CGFloat {
        let sorted = shots.map(\.aspect).sorted()
        return sorted.isEmpty ? 0.75 : CGFloat(sorted[sorted.count / 2])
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
