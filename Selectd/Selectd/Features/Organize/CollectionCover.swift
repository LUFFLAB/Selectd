import Photos
import SwiftUI

struct CollectionCover: View {
    enum Kind {
        case similar, movies, shuffle, unfiled, screenshots

        var title: LocalizedStringKey {
            switch self {
            case .similar: "sort.similar"
            case .movies: "media.videos"
            case .shuffle: "moments.mix"
            case .unfiled: "moments.outside"
            case .screenshots: "sort.screenshots"
            }
        }
    }

    let kind: Kind
    let samples: [PHAsset]
    let count: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 7) {
            icon
            Text(kind.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 38)
        .background(Color.primary.opacity(scheme == .dark ? 0.09 : 0.048), in: Capsule())
        .frame(minHeight: 44)
        .contentShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title)
        .accessibilityValue(itemCount(count))
    }

    @ViewBuilder
    private var icon: some View {
        switch kind {
        case .similar:
            ZStack {
                ForEach(samples.indices.reversed(), id: \.self) { index in
                    LibraryImage(asset: samples[index], pixels: 96)
                        .frame(width: 18, height: 21)
                        .clipShape(.rect(cornerRadius: 5))
                        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.white, lineWidth: 1) }
                        .rotationEffect(.degrees(index == 0 ? 6 : -11))
                        .offset(x: index == 0 ? 4 : -4, y: index == 0 ? 1 : -1)
                }
            }
            .frame(width: 26, height: 24)
        case .movies:
            if let asset = samples.first {
                LibraryImage(asset: asset, pixels: 100)
                    .frame(width: 24, height: 21)
                    .overlay(Color.black.opacity(0.23))
                    .clipShape(.rect(cornerRadius: 6))
                    .overlay { Image(systemName: "play.fill").font(.caption2.bold()).foregroundStyle(.white) }
            }
        case .shuffle:
            Image(systemName: "shuffle").font(.subheadline.bold())
        case .unfiled, .screenshots:
            Image(systemName: kind == .unfiled ? "folder" : "viewfinder")
                .font(.subheadline.weight(.semibold))
        }
    }
}

struct StackPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.86 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}
