import AVFoundation
import Photos
import SwiftUI

struct ClipPlayerView: View {
    let asset: PHAsset
    var suspended = false
    @State private var playback = ClipPlayback()

    var body: some View {
        ClipStage(asset: asset, playback: playback, suspended: suspended)
            .background { ClipBackdrop(asset: asset) }
            .overlay(alignment: .bottom) {
                HStack(spacing: 12) {
                    ClipTimeline(playback: playback)
                    ClipSoundButton(playback: playback)
                }
                .padding(.horizontal, 16)
            }
            .environment(\.colorScheme, .dark)
    }
}

struct ClipBackdrop: View {
    let asset: PHAsset

    var body: some View {
        Color.black
            .overlay {
                LibraryImage(asset: asset, pixels: 180)
                    .scaleEffect(1.18)
                    .blur(radius: 40)
                    .opacity(0.56)
            }
            .clipped()
            .allowsHitTesting(false)
    }
}

struct ClipPoster: View {
    let asset: PHAsset
    let fill: Bool
    var pixels: CGFloat = 1000

    var body: some View {
        if fill {
            LibraryImage(asset: asset, pixels: pixels)
        } else {
            ClipBackdrop(asset: asset)
                .overlay { LibraryImage(asset: asset, pixels: pixels, fit: true) }
        }
    }
}

struct ClipStage: View {
    let asset: PHAsset
    let playback: ClipPlayback
    var suspended = false
    var fill = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if !playback.isReady {
                ClipPoster(asset: asset, fill: fill)
                    .id(asset.localIdentifier)
            }
            if let player = playback.player {
                ClipLayer(player: player, fill: fill)
                    .opacity(playback.isReady ? 1 : 0)
            }
            if playback.failed {
                Button { playback.retry(asset) } label: {
                    Label {
                        Text("retry", tableName: "Clips")
                    } icon: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.glass)
            } else if playback.isReady {
                Button { playback.togglePlayback() } label: {
                    Color.clear.overlay {
                        if !playback.wantsPlay {
                            Image(systemName: "play.fill")
                                .font(.title)
                                .foregroundStyle(.white)
                                .frame(width: 70, height: 70)
                                .glassEffect(.regular.interactive(), in: Circle())
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(playback.wantsPlay ? "pause" : "play", tableName: "Clips"))
                .accessibilityValue(asset.displayDate)
            } else {
                ProgressView().tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onChange(of: scenePhase == .active && !suspended, initial: true) { _, active in
            playback.setActive(active, asset: asset)
        }
        .onChange(of: asset.localIdentifier) {
            playback.stop()
            playback.setActive(scenePhase == .active && !suspended, asset: asset)
        }
        .onDisappear { playback.stop() }
    }
}

private struct ClipLayer: UIViewRepresentable {
    let player: AVPlayer
    let fill: Bool

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        guard let layer = view.layer as? AVPlayerLayer else { return }
        layer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        if layer.player !== player { layer.player = player }
    }
}

struct ClipSoundButton: View {
    let playback: ClipPlayback

    var body: some View {
        Button { playback.isMuted.toggle() } label: {
            Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(playback.isMuted ? "unmute" : "mute", tableName: "Clips"))
    }
}

struct ClipTimeline: View {
    let playback: ClipPlayback
    @GestureState private var touching = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let progress = min(1, max(0, playback.elapsed / max(playback.duration, 0.01)))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.35))
                Capsule().fill(.white).frame(width: width * progress)
                if touching {
                    Circle().fill(.white).frame(width: 13, height: 13)
                        .offset(x: max(0, (width - 13) * progress))
                }
            }
            .frame(height: touching ? 6 : 3)
            .frame(height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($touching) { _, state, _ in state = true }
                .onChanged { drag in
                    let value = min(1, max(0, drag.location.x / max(width, 1)))
                    playback.seek(to: value * playback.duration)
                }
            )
            .onChange(of: touching) { _, editing in playback.setScrubbing(editing) }
            .overlay(alignment: .top) {
                if touching {
                    Text(Duration.seconds(playback.elapsed), format: .time(pattern: playback.duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
                        .font(.subheadline.monospacedDigit().bold())
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .glassEffect()
                        .offset(y: -26)
                }
            }
        }
        .frame(height: 44)
        .disabled(!playback.isReady)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("seek", tableName: "Clips"))
        .accessibilityValue(Text(Duration.seconds(playback.elapsed), format: .time(pattern: .minuteSecond)))
        .accessibilityAdjustableAction { direction in
            let next = playback.elapsed + (direction == .increment ? 5 : -5)
            playback.seek(to: min(playback.duration, max(0, next)))
        }
    }
}
