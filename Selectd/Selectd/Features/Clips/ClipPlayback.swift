import AVFoundation
import Observation
import Photos

@MainActor
@Observable
final class ClipPlayback {
    private(set) var player: AVPlayer?
    private(set) var isReady = false
    private(set) var failed = false
    private(set) var wantsPlay = true
    private(set) var elapsed = 0.0
    private(set) var duration = 0.0
    var isMuted: Bool {
        didSet { player?.isMuted = isMuted }
    }

    private var isActive = false
    private var scrubbing = false
    private var generation = 0
    private var request: PHImageRequestID?
    private var statusObservation: NSKeyValueObservation?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?

    init(isMuted: Bool = true) {
        self.isMuted = isMuted
    }

    func setActive(_ active: Bool, asset: PHAsset) {
        guard active else {
            pauseForTransition()
            return
        }
        guard PHAsset.fetchAssets(withLocalIdentifiers: [asset.localIdentifier], options: nil).firstObject != nil else {
            stop()
            failed = true
            return
        }
        isActive = true
        if player == nil, request == nil, !failed {
            load(asset)
        } else {
            updatePlayback()
        }
    }

    func pauseForTransition() {
        isActive = false
        scrubbing = false
        cancelRequest()
        player?.pause()
    }

    func stop() {
        pauseForTransition()
        statusObservation?.invalidate()
        statusObservation = nil
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        timeObserver = nil
        endObserver = nil
        failureObserver = nil
        player = nil
        isReady = false
        failed = false
        elapsed = 0
    }

    func retry(_ asset: PHAsset) {
        stop()
        setActive(true, asset: asset)
    }

    func togglePlayback() {
        guard isReady else { return }
        wantsPlay.toggle()
        updatePlayback()
    }

    func setScrubbing(_ editing: Bool) {
        scrubbing = editing
        updatePlayback()
    }

    func seek(to seconds: Double) {
        guard isReady else { return }
        elapsed = seconds
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                     toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func cancelRequest() {
        generation += 1
        if let request { PHImageManager.default().cancelImageRequest(request) }
        request = nil
    }

    private func load(_ asset: PHAsset) {
        duration = asset.duration.isFinite ? max(0, asset.duration) : 0
        let token = generation
        let options = PHVideoRequestOptions()
        options.deliveryMode = .automatic
        options.isNetworkAccessAllowed = true
        request = PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, generation == token else { return }
                request = nil
                guard let item else {
                    failed = true
                    return
                }
                prepare(item)
            }
        }
    }

    private func prepare(_ item: AVPlayerItem) {
        let player = AVPlayer(playerItem: item)
        player.isMuted = isMuted
        self.player = player
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, self.player?.currentItem === item else { return }
                if item.status == .failed {
                    markFailed()
                } else if item.status == .readyToPlay {
                    if item.duration.seconds.isFinite, item.duration.seconds > 0 {
                        duration = item.duration.seconds
                    }
                    isReady = true
                    updatePlayback()
                }
            }
        }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 10), queue: .main
        ) { [weak self, weak player] time in
            Task { @MainActor [weak self, weak player] in
                guard let self, let player, self.player === player, !scrubbing, time.seconds.isFinite else { return }
                elapsed = max(0, min(duration, time.seconds))
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self, weak item] _ in
            Task { @MainActor [weak self, weak item] in
                guard let self, let item, self.player?.currentItem === item, !scrubbing else { return }
                seek(to: 0)
                updatePlayback()
            }
        }
        failureObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self, weak item] _ in
            Task { @MainActor [weak self, weak item] in
                guard let self, let item, self.player?.currentItem === item else { return }
                markFailed()
            }
        }
    }

    private func updatePlayback() {
        if isActive && wantsPlay && isReady && !scrubbing {
            if elapsed >= duration, duration > 0 { seek(to: 0) }
            player?.play()
        } else {
            player?.pause()
        }
    }

    private func markFailed() {
        isReady = false
        failed = true
        player?.pause()
    }
}
