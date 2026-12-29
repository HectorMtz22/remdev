import AVFoundation

private enum AVNotifications {
    static var failedToPlayToEnd: Notification.Name {
        if #available(macOS 27.0, *) {
            return AVPlayerItem.failedToPlayToEndTimeNotification
        }
        return .AVPlayerItemFailedToPlayToEndTime
    }

    static var playbackStalled: Notification.Name {
        if #available(macOS 27.0, *) {
            return AVPlayerItem.playbackStalledNotification
        }
        return .AVPlayerItemPlaybackStalled
    }

    static var didPlayToEnd: Notification.Name {
        if #available(macOS 27.0, *) {
            return AVPlayerItem.didPlayToEndTimeNotification
        }
        return .AVPlayerItemDidPlayToEndTime
    }
}

protocol VideoEngineDelegate: AnyObject {
    func videoEngineDidFailPermanently(_ engine: VideoEngine, error: Error?)
}

class VideoEngine {
    private(set) var player: AVQueuePlayer
    weak var delegate: VideoEngineDelegate?

    /// Called on the main queue when the player instance is replaced during recreation.
    var onPlayerRecreated: ((AVQueuePlayer) -> Void)?

    private var looper: AVPlayerLooper?
    private var errorObserver: NSObjectProtocol?
    private var stallObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var bufferObservation: NSKeyValueObservation?

    private let url: URL
    private var retryCount = 0
    private let maxRetries = 3
    private let retryDelays: [TimeInterval] = [2, 4, 6]
    private var hasRecreatedPlayer = false

    /// What the app last asked for. Recovery paths restart the pipeline on
    /// their own schedule and must not turn a paused wallpaper back on.
    private var wantsPlayback = true
    private var pendingRetry: DispatchWorkItem?

    init(url: URL, maxResolution: CGSize? = nil) {
        self.url = url
        self.maxResolution = maxResolution
        self.player = AVQueuePlayer()
        player.automaticallyWaitsToMinimizeStalling = false
        startPlayback()
    }

    /// Backstop: anything still holding the player (a layer, a pending
    /// autorelease) would keep it decoding after the engine is gone.
    deinit { tearDown() }

    private let maxResolution: CGSize?

    // MARK: - Transport

    /// Safe before the looper has attached an item: playback starts once it does.
    func play() {
        wantsPlayback = true
        player.play()
    }

    func pause() {
        wantsPlayback = false
        player.pause()
    }

    /// The items currently cycled by the looper (empty in the manual-loop fallback).
    var loopingItems: [AVPlayerItem] { looper?.loopingPlayerItems ?? [] }

    /// The observers below listen to every AVPlayerItem in the process.
    private func ownsItem(of notification: Notification) -> Bool {
        guard let item = notification.object as? AVPlayerItem else { return false }
        return loopingItems.contains(item) || player.items().contains(item)
    }

    private func startPlayback() {
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(
            asset: asset,
            automaticallyLoadedAssetKeys: ["playable", "duration", "tracks"]
        )
        item.preferredForwardBufferDuration = 5

        // Decode at display resolution, not the video's native resolution
        if let res = maxResolution {
            item.preferredMaximumResolution = res
        }

        // Clean up previous looper/observers before creating new ones
        cleanupObservers()

        looper = AVPlayerLooper(player: player, templateItem: item)

        observeBufferReset()

        // Monitor looper status for failures
        statusObservation = looper?.observe(\.status, options: [.new]) { [weak self] looper, _ in
            guard let self else { return }
            if looper.status == .failed {
                self.handlePlaybackError(looper.error)
            }
        }

        // Observe item failures
        errorObserver = NotificationCenter.default.addObserver(
            forName: AVNotifications.failedToPlayToEnd,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self, self.ownsItem(of: notification) else { return }
            let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            self.handlePlaybackError(error)
        }

        // Observe stalls
        stallObserver = NotificationCenter.default.addObserver(
            forName: AVNotifications.playbackStalled,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            // Not progressing is expected while paused — nothing to recover.
            guard let self, self.wantsPlayback, self.ownsItem(of: notification) else { return }
            self.handlePlaybackError(nil)
        }

        if wantsPlayback { player.play() }
    }

    private func handlePlaybackError(_ error: Error?) {
        // One failure often reports through several observers; coalesce
        // them into a single pending retry.
        guard pendingRetry == nil else { return }
        guard retryCount < maxRetries else {
            // Exhausted retries — try manual seek-based loop as last resort
            fallbackToManualLoop()
            return
        }

        let delay = retryDelays[retryCount]
        retryCount += 1

        let retry = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingRetry = nil
            guard FileManager.default.fileExists(atPath: self.url.path) else {
                self.delegate?.videoEngineDidFailPermanently(self, error: error)
                return
            }
            self.player.removeAllItems()
            self.startPlayback()
        }
        pendingRetry = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: retry)
    }

    private func fallbackToManualLoop() {
        cleanupObservers()
        looper?.disableLooping()
        looper = nil

        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 5
        if let res = maxResolution {
            item.preferredMaximumResolution = res
        }
        player.removeAllItems()
        // A queue player drops finished items by default, leaving the seek
        // below nothing to restart. Never undone: this player only leaves the
        // fallback by being replaced.
        player.actionAtItemEnd = .none
        player.insert(item, after: nil)
        observeBufferReset()

        errorObserver = NotificationCenter.default.addObserver(
            forName: AVNotifications.didPlayToEnd,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.player.seek(to: .zero)
            if self.wantsPlayback { self.player.play() }
        }

        // Watch for the manual loop itself failing — trigger full recreation
        stallObserver = NotificationCenter.default.addObserver(
            forName: AVNotifications.failedToPlayToEnd,
            object: item,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            self.recreatePlayer(error)
        }

        // Watchdog: if player stays paused unexpectedly for 8s, recreate
        startTimeControlWatchdog()

        if wantsPlayback { player.play() }
    }

    // MARK: - Experimental: Full Player Recreation

    /// Nuclear option — tears down the current AVQueuePlayer entirely and builds
    /// a fresh one. This handles cases where the player's internal decode pipeline
    /// is wedged and no amount of item-level retry will fix it.
    private func recreatePlayer(_ error: Error?) {
        guard !hasRecreatedPlayer else {
            // Already tried once — give up permanently
            delegate?.videoEngineDidFailPermanently(self, error: error)
            return
        }
        hasRecreatedPlayer = true

        // Tear down old player completely
        cleanupObservers()
        looper?.disableLooping()
        looper = nil
        player.pause()
        player.removeAllItems()

        // Build a brand new player
        let newPlayer = AVQueuePlayer()
        newPlayer.automaticallyWaitsToMinimizeStalling = false
        newPlayer.isMuted = player.isMuted
        player = newPlayer

        // Reset retry state so the new player gets fresh attempts
        retryCount = 0

        // Notify the view layer so AVPlayerLayer can rebind
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onPlayerRecreated?(self.player)
        }

        startPlayback()
    }

    /// After an item reaches .readyToPlay, drop the seeded forward buffer —
    /// Apple guidance for local files: only buffer what's needed to start.
    /// Observed on the player's currentItem so it covers looper items (which are
    /// copies of the template, never attached to a player themselves) and the
    /// manual-loop fallback item alike.
    private func observeBufferReset() {
        bufferObservation?.invalidate()
        bufferObservation = player.observe(\.currentItem?.status, options: [.initial, .new]) { player, _ in
            guard let item = player.currentItem, item.status == .readyToPlay else { return }
            DispatchQueue.main.async {
                item.preferredForwardBufferDuration = .zero
            }
        }
    }

    /// Monitors `timeControlStatus` — if the player is supposed to be playing
    /// but stalls for too long, triggers recreation.
    private func startTimeControlWatchdog() {
        timeControlObservation?.invalidate()
        var stallStart: Date?

        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            guard let self else { return }
            switch player.timeControlStatus {
            case .paused, .waitingToPlayAtSpecifiedRate:
                // A requested pause isn't a stall; also voids checks already
                // armed, so they can't fire right after a resume.
                guard self.wantsPlayback else {
                    stallStart = nil
                    return
                }
                if stallStart == nil { stallStart = Date() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                    // nil observation: torn down since this was scheduled
                    guard let self, self.wantsPlayback,
                          self.timeControlObservation != nil else { return }
                    guard let start = stallStart,
                          Date().timeIntervalSince(start) >= 8,
                          self.player.timeControlStatus != .playing else { return }
                    stallStart = nil
                    self.recreatePlayer(nil)
                }
            case .playing:
                stallStart = nil
            @unknown default:
                break
            }
        }
    }

    private func cleanupObservers() {
        if let obs = errorObserver {
            NotificationCenter.default.removeObserver(obs)
            errorObserver = nil
        }
        if let obs = stallObserver {
            NotificationCenter.default.removeObserver(obs)
            stallObserver = nil
        }
        statusObservation?.invalidate()
        statusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil
        bufferObservation?.invalidate()
        bufferObservation = nil
    }

    func tearDown() {
        wantsPlayback = false
        pendingRetry?.cancel()
        pendingRetry = nil
        cleanupObservers()
        looper?.disableLooping()
        looper = nil
        player.pause()
        player.removeAllItems()
    }

    var isMuted: Bool {
        get { player.isMuted }
        set { player.isMuted = newValue }
    }
}
