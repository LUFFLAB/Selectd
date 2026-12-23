import SwiftUI

struct ActionButtonStyle: ButtonStyle {
    enum Tone {
        case primary, tinted, neutral, destructive
    }

    var tone: Tone = .primary
    var compact = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var foreground: Color {
        switch tone {
        case .primary: scheme == .dark ? Color.canvas : .white
        case .tinted: .accentColor
        case .neutral: .primary
        case .destructive: scheme == .dark ? Color(red: 1, green: 0.49, blue: 0.48) : Color(red: 0.78, green: 0.16, blue: 0.20)
        }
    }

    private var fill: Color {
        switch tone {
        case .primary: .accentColor
        case .tinted: .seafoam
        case .neutral: .primary.opacity(scheme == .dark ? 0.1 : 0.055)
        case .destructive: .red.opacity(0.095)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 13 : 17, style: .continuous)
        configuration.label
            .font(compact ? .subheadline.weight(.semibold) : .headline)
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .padding(.horizontal, compact ? 17 : 14)
            .padding(.vertical, 6)
            .frame(minHeight: compact ? 44 : 56)
            .background(fill, in: shape)
            .overlay { if configuration.isPressed { shape.fill(.black.opacity(0.075)) } }
            .contentShape(shape)
            .opacity(enabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.13), value: configuration.isPressed)
    }
}
