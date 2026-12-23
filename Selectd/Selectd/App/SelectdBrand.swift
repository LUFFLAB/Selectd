import SwiftUI

struct SelectdMark: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.13)
                .fill(LinearGradient(colors: [Color(red: 0, green: 0.73, blue: 0.63),
                                              Color(red: 0, green: 0.39, blue: 0.36)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .rotationEffect(.degrees(-13))
                .offset(x: -size * 0.09, y: -size * 0.05)
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [Color(red: 0.32, green: 0.89, blue: 0.94),
                                        Color(red: 0.85, green: 1, blue: 0.98)],
                               startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(red: 1, green: 0.79, blue: 0.20))
                    .frame(width: size * 0.21, height: size * 0.21)
                    .padding(size * 0.085)
                hills
            }
            .clipShape(.rect(cornerRadius: size * 0.078))
            .padding(size * 0.057)
            .background(.white, in: .rect(cornerRadius: size * 0.13))
            .rotationEffect(.degrees(10))
            .offset(x: size * 0.09, y: size * 0.05)
            .shadow(color: .black.opacity(0.17), radius: size * 0.035, y: size * 0.028)
        }
        .frame(width: size * 0.76, height: size * 0.76)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var hills: some View {
        GeometryReader { box in
            let w = box.size.width
            let h = box.size.height
            Path { path in
                path.move(to: CGPoint(x: 0, y: h * 0.48))
                path.addCurve(to: CGPoint(x: w * 0.86, y: h), control1: CGPoint(x: w * 0.34, y: h * 0.47),
                              control2: CGPoint(x: w * 0.59, y: h * 0.94))
                path.addLine(to: CGPoint(x: 0, y: h))
            }.fill(Color(red: 0.02, green: 0.75, blue: 0.63))
            Path { path in
                path.move(to: CGPoint(x: w, y: h * 0.41))
                path.addCurve(to: CGPoint(x: w * 0.26, y: h), control1: CGPoint(x: w * 0.72, y: h * 0.42),
                              control2: CGPoint(x: w * 0.52, y: h * 0.84))
                path.addLine(to: CGPoint(x: w, y: h))
            }.fill(Color(red: 0, green: 0.48, blue: 0.38))
        }
    }
}

struct SelectdWordmark: View {
    var size: CGFloat = 32

    var body: some View {
        HStack(spacing: size * 0.20) {
            SelectdMark(size: size * 1.12)
            Text(verbatim: "Selectd")
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .tracking(-size * 0.048)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityAddTraits(.isHeader)
    }
}
