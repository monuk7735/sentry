import SwiftUI
import AVFoundation

struct ScreensaverVideoView: NSViewRepresentable {
    let url: URL
    var posterImage: CGImage? = nil
    var isPlaying: Bool = true
    var useSharedPlayer: Bool = false

    func makeNSView(context: Context) -> ScreensaverPlayerView {
        let view = ScreensaverPlayerView()
        view.update(url: url, posterImage: posterImage, isPlaying: isPlaying, useSharedPlayer: useSharedPlayer)
        return view
    }

    func updateNSView(_ nsView: ScreensaverPlayerView, context: Context) {
        nsView.update(url: url, posterImage: posterImage, isPlaying: isPlaying, useSharedPlayer: useSharedPlayer)
    }

    static func dismantleNSView(_ nsView: ScreensaverPlayerView, coordinator: ()) {
        nsView.stop()
    }
}

private final class LoopingVideoPlayer {
    let queuePlayer = AVQueuePlayer()
    let url: URL
    private let looper: AVPlayerLooper
    private var sleepObservers: [NSObjectProtocol] = []

    init(url: URL) {
        self.url = url
        queuePlayer.isMuted = true
        queuePlayer.allowsExternalPlayback = false
        queuePlayer.automaticallyWaitsToMinimizeStalling = false
        queuePlayer.preventsDisplaySleepDuringVideoPlayback = false
        self.looper = AVPlayerLooper(player: queuePlayer, templateItem: AVPlayerItem(url: url))
        registerSleepObservers()
        queuePlayer.play()
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in sleepObservers {
            center.removeObserver(observer)
        }
        sleepObservers.removeAll()
        queuePlayer.pause()
        looper.disableLooping()
        queuePlayer.removeAllItems()
    }

    private func registerSleepObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let sleep = center.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.queuePlayer.pause()
        }
        let wake = center.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.queuePlayer.play()
        }
        sleepObservers = [sleep, wake]
    }
}

@MainActor
private final class SharedScreensaverPlayer {
    static let shared = SharedScreensaverPlayer()

    private var activeTokens: Set<ObjectIdentifier> = []
    private var loopingPlayer: LoopingVideoPlayer?

    private init() {}

    func acquire(for view: ScreensaverPlayerView, url: URL) -> AVQueuePlayer {
        activeTokens.insert(ObjectIdentifier(view))
        if let existing = loopingPlayer, existing.url == url {
            return existing.queuePlayer
        }
        loopingPlayer?.stop()
        let created = LoopingVideoPlayer(url: url)
        loopingPlayer = created
        return created.queuePlayer
    }

    func release(for view: ScreensaverPlayerView) {
        activeTokens.remove(ObjectIdentifier(view))
        if activeTokens.isEmpty {
            loopingPlayer?.stop()
            loopingPlayer = nil
        }
    }
}

final class ScreensaverPlayerView: NSView {
    private let posterLayer = CALayer()
    private let playerLayer = AVPlayerLayer()
    private var localPlayer: LoopingVideoPlayer?
    private var isUsingSharedPlayer = false
    private var currentURL: URL?
    private var readyObserver: NSKeyValueObservation?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        posterLayer.contentsGravity = .resizeAspectFill
        posterLayer.masksToBounds = true
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.opacity = 0
        layer?.addSublayer(posterLayer)
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        posterLayer.frame = bounds
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    func update(url: URL, posterImage: CGImage? = nil, isPlaying: Bool = true, useSharedPlayer: Bool = false) {
        if !isPlaying {
            stop()
            posterLayer.contents = posterImage
            return
        }
        if posterLayer.contents == nil, let posterImage {
            posterLayer.contents = posterImage
        }
        guard currentURL != url || isUsingSharedPlayer != useSharedPlayer else { return }
        stop()
        currentURL = url
        isUsingSharedPlayer = useSharedPlayer
        posterLayer.contents = posterImage

        let queuePlayer: AVQueuePlayer
        if useSharedPlayer {
            queuePlayer = SharedScreensaverPlayer.shared.acquire(for: self, url: url)
        } else {
            let created = LoopingVideoPlayer(url: url)
            localPlayer = created
            queuePlayer = created.queuePlayer
        }

        playerLayer.opacity = 0
        playerLayer.player = queuePlayer

        readyObserver = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                if self.posterLayer.contents != nil {
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    self.playerLayer.opacity = 1
                    self.posterLayer.contents = nil
                    CATransaction.commit()
                } else {
                    self.playerLayer.opacity = 1
                }
            }
        }
    }

    func stop() {
        readyObserver?.invalidate()
        readyObserver = nil
        playerLayer.player = nil
        playerLayer.opacity = 0
        posterLayer.contents = nil

        if isUsingSharedPlayer {
            SharedScreensaverPlayer.shared.release(for: self)
        }
        localPlayer?.stop()
        localPlayer = nil
        isUsingSharedPlayer = false
        currentURL = nil
    }
}