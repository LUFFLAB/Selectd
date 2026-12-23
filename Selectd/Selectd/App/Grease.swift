import SwiftUI

extension Color {
    /// 밀착 인화지에 고른 컷을 표시하는 색연필. 남긴다는 뜻으로만 쓴다.
    static let grease = Color(red: 1, green: 0.80, blue: 0.10)
    /// 버린다는 뜻으로만 쓴다.
    static let cut = Color(red: 1, green: 0.27, blue: 0.22)
}

/// 한 바퀴를 조금 넘겨 겹쳐 그린 색연필 동그라미
struct GreaseCircle: Shape {
    var progress: CGFloat = 1
    var seed = 0

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let turn = CGFloat(seed % 7) * 0.13
        let start = -CGFloat.pi * 0.62 + turn
        let sweep = CGFloat.pi * 2.22
        let steps = 72
        let drawn = max(0, min(1, progress))
        guard drawn > 0 else { return Path() }
        let points = (0...steps).map { step -> CGPoint in
            let t = CGFloat(step) / CGFloat(steps) * drawn
            let angle = start + sweep * t
            // 시작은 안쪽, 끝은 바깥쪽으로 어긋나 두 끝이 스친다.
            let radius = 0.93 + 0.075 * t + 0.022 * sin(angle * 2 + turn * 5)
            return CGPoint(x: rect.midX + cos(angle) * rect.width / 2 * radius,
                           y: rect.midY + sin(angle) * rect.height / 2 * radius)
        }
        return Path { path in
            path.move(to: points[0])
            for (a, b) in zip(points.dropFirst(), points.dropFirst(2)) {
                path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
            }
            path.addLine(to: points[steps])
        }
    }
}

struct GreaseCross: Shape {
    var progress: CGFloat = 1

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let first = min(1, max(0, progress * 2))
        let second = min(1, max(0, progress * 2 - 1))
        let bow = min(rect.width, rect.height) * 0.05
        return Path { path in
            func stroke(from a: CGPoint, to b: CGPoint, bend: CGFloat, amount: CGFloat) {
                guard amount > 0 else { return }
                let end = CGPoint(x: a.x + (b.x - a.x) * amount, y: a.y + (b.y - a.y) * amount)
                path.move(to: a)
                path.addQuadCurve(to: end, control: CGPoint(x: (a.x + end.x) / 2 + bend, y: (a.y + end.y) / 2 + bend))
            }
            stroke(from: CGPoint(x: rect.minX, y: rect.minY + bow), to: CGPoint(x: rect.maxX, y: rect.maxY),
                   bend: bow, amount: first)
            stroke(from: CGPoint(x: rect.maxX, y: rect.minY), to: CGPoint(x: rect.minX + bow, y: rect.maxY),
                   bend: -bow, amount: second)
        }
    }
}

struct GreaseMark: View {
    enum Kind { case circle, cross }

    let kind: Kind
    var progress: CGFloat = 1
    var seed = 0

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let width = max(2.2, min(6, side * 0.04))
            let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
            Group {
                switch kind {
                case .circle:
                    GreaseCircle(progress: progress, seed: seed).stroke(Color.grease, style: style)
                        .padding(width / 2 + side * 0.02)
                case .cross:
                    GreaseCross(progress: progress).stroke(Color.cut, style: style)
                        .frame(width: side * 0.46, height: side * 0.46)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .shadow(color: .black.opacity(0.28), radius: width * 0.35)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension String {
    /// 실행할 때마다 달라지는 hashValue 대신 동그라미 모양을 고정한다.
    var greaseSeed: Int { utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0xFFFF } }
}

enum Haptic {
    case pass, circle, cut, drop, armed, undo

    func play() {
        guard UserDefaults.standard.object(forKey: "haptic_enabled") as? Bool ?? true else { return }
        switch self {
        case .pass: Self.soft.impactOccurred(intensity: 0.55)
        case .circle: Self.rigid.impactOccurred(intensity: 0.7)
        case .cut, .armed: Self.selection.selectionChanged()
        case .drop: Self.heavy.impactOccurred(intensity: 0.8)
        case .undo: Self.soft.impactOccurred(intensity: 0.9)
        }
    }

    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()
}
