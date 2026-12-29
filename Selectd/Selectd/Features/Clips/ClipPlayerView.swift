import AVFoundation
import Photos
import SwiftUI

struct ClipStage: View {
    let shot: Shot
    /// 화면 전체 크기. 재생 막대는 영상 모양과 상관없이 같은 자리에 둔다.
    let stage: CGSize
    let held: Bool
    @Binding var muted: Bool
    /// 영상마다 따로 갖는다. 함께 쓰면 사라지는 영상이 새 영상을 멈춘다.
    @State private var playback = ClipPlayback()
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let rect = shot.rect(in: stage)
        ZStack {
            ZStack {
                ShotImage(id: shot.id, size: .full, isShown: true)
                if let player = playback.player {
                    ClipLayer(player: player)
                        .opacity(playback.isReady ? 1 : 0)
                }
            }
            .frame(width: rect.width, height: rect.height)
            if playback.failed, let asset = photos.assets[shot.id] {
                Button { playback.retry(asset) } label: {
                    Label {
                        Text("retry", tableName: "Clips")
                    } icon: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.glass)
            }
        }
        .frame(width: stage.width, height: stage.height)
        .overlay(alignment: .bottom) {
            HStack(spacing: 6) {
                ClipTimeline(playback: playback)
                ClipSoundButton(muted: $muted)
            }
            .padding(.horizontal, 16)
        }
        .onChange(of: scenePhase == .active, initial: true) { _, active in
            guard let asset = photos.assets[shot.id] else { return }
            playback.isMuted = muted
            playback.setActive(active, asset: asset)
        }
        .onChange(of: held) { _, held in playback.setScrubbing(held) }
        .onChange(of: muted) { _, muted in playback.isMuted = muted }
        // 포스터를 받지 못해도 영상이 나오면 본 것이다.
        .onChange(of: playback.isReady) { _, ready in if ready { photos.seen.show(shot.id, hasPicture: true) } }
        .onDisappear { playback.stop() }
    }
}

private struct ClipLayer: UIViewRepresentable {
    let player: AVPlayer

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
        layer.videoGravity = .resizeAspect
        if layer.player !== player { layer.player = player }
    }
}

struct ClipSoundButton: View {
    @Binding var muted: Bool

    var body: some View {
        Button { muted.toggle() } label: {
            Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(muted ? "unmute" : "mute", tableName: "Clips"))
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
