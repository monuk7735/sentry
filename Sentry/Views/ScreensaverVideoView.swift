import SwiftUI
import AVFoundation

struct ScreensaverVideoView: NSViewRepresentable {
    let url: URL
    var posterImage: CGImage? = nil
    var isPlaying: Bool = true

    func makeNSView(context: Context) -> ScreensaverPlayerView {
        let view = ScreensaverPlayerView()
        view.update(url: url, posterImage: posterImage, isPlaying: isPlaying)
        return view
    }

    func updateNSView(_ nsView: ScreensaverPlayerView, context: Context) {
        nsView.update(url: url, posterImage: posterImage, isPlaying: isPlaying)
    }

    static func dismantleNSView(_ nsView: ScreensaverPlayerView, coordinator: ()) {
        nsView.stop()
    }
}

final class ScreensaverPlayerView: NSView {
    private let posterLayer = CALayer()
    private let playerLayer = AVPlayerLayer()
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var currentURL: URL?
    private var readyObserver: NSKeyValueObservation?
    private var sleepObservers: [NSObjectProtocol] = []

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

    func update(url: URL, posterImage: CGImage? = nil, isPlaying: Bool = true) {
        if !isPlaying {
            stop()
            posterLayer.contents = posterImage
            return
        }
        if posterLayer.contents == nil, let posterImage {
            posterLayer.contents = posterImage
        }
        guard currentURL != url else { return }
        stop()
        currentURL = url
        posterLayer.contents = posterImage

        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = true
        queuePlayer.allowsExternalPlayback = false
        queuePlayer.automaticallyWaitsToMinimizeStalling = false
        queuePlayer.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: queuePlayer, templateItem: AVPlayerItem(url: url))
        player = queuePlayer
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
                    CATransaction.commit()
                } else {
                    self.playerLayer.opacity = 1
                }
            }
        }

        registerSleepObservers()
        queuePlayer.play()
    }

    func stop() {
        removeSleepObservers()
        readyObserver?.invalidate()
        readyObserver = nil
        player?.pause()
        looper?.disableLooping()
        player?.removeAllItems()
        playerLayer.player = nil
        playerLayer.opacity = 0
        posterLayer.contents = nil
        looper = nil
        player = nil
        currentURL = nil
    }

    private func registerSleepObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let sleep = center.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.player?.pause()
        }
        let wake = center.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.player?.play()
        }
        sleepObservers = [sleep, wake]
    }

    private func removeSleepObservers() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in sleepObservers {
            center.removeObserver(observer)
        }
        sleepObservers.removeAll()
    }
}