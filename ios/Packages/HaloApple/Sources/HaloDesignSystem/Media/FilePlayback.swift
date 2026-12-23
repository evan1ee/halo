@preconcurrency import AVFoundation
import Observation

/// Plays one video or audio file from disk, and says when the file can't be played.
@MainActor @Observable
final class FilePlayback {
    private(set) var player: AVPlayer?
    private(set) var failed = false
    /// The first frame or sound can play: until then the page says it is loading.
    private(set) var ready = false
    private(set) var isPlaying = false
    /// Seconds; `duration` is 0 until it is known.
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var playingObservation: NSKeyValueObservation?
    @ObservationIgnored private var failObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var timeObserver: Any?

    func start(_ fileURL: URL) {
        guard player == nil else { return }
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])  // best-effort: plays in the current category
        try? session.setActive(true)  // best-effort: playback activates it too
        #endif
        let item = AVPlayerItem(url: fileURL)
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            let status = observed.status, length = observed.duration.seconds
            Task { @MainActor in self?.statusChanged(status, duration: length) }
        }
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.failed = true }
        }
        let player = AVPlayer(playerItem: item)
        playingObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
            let playing = observed.timeControlStatus != .paused
            Task { @MainActor in self?.isPlaying = playing }
        }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { [weak self] now in
            MainActor.assumeIsolated { self?.time = now.seconds }
        }
        self.player = player
        player.play()
    }

    private func statusChanged(_ status: AVPlayerItem.Status, duration: Double) {
        guard player != nil else { return }
        switch status {
        case .failed: failed = true
        case .readyToPlay:
            ready = true
            if duration.isFinite { self.duration = duration }
        default: break
        }
    }

    func pause() { player?.pause() }

    /// Plays or pauses; from the end it starts again.
    func toggle() {
        guard let player else { return }
        if isPlaying { return player.pause() }
        if duration > 0, time >= duration - 0.1 { seek(to: 0) }
        player.play()
    }

    func seek(to seconds: Double) {
        time = seconds
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stop() {
        guard player != nil else { return }
        statusObservation?.invalidate()
        statusObservation = nil
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        failObserver = nil
        playingObservation?.invalidate()
        playingObservation = nil
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        timeObserver = nil
        ready = false
        isPlaying = false
        time = 0
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)  // best-effort: other apps' audio resumes
        #endif
    }
}
