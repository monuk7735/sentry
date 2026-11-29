import SwiftUI
import AVFoundation

struct ScreensaverVideoView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> ScreensaverPlayerView {
        let view = ScreensaverPlayerView()
        view.play(url: url)
        return view
    }

    func updateNSView(_ nsView: ScreensaverPlayerView, context: Context) {
        nsView.play(url: url)
    }

    static func dismantleNSView(_ nsView: ScreensaverPlayerView, coordinator: ()) {
        nsView.stop()
    }
}

final class ScreensaverPlayerView: NSView {
    private let playerLayer = AVPlayerLayer()
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var currentURL: URL?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    func play(url: URL) {
        guard currentURL != url else { return }
        stop()
        currentURL = url
        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = true
        looper = AVPlayerLooper(player: queuePlayer, templateItem: AVPlayerItem(url: url))
        player = queuePlayer
        playerLayer.player = queuePlayer
        queuePlayer.play()
    }

    func stop() {
        player?.pause()
        looper?.disableLooping()
        player?.removeAllItems()
        playerLayer.player = nil
        looper = nil
        player = nil
        currentURL = nil
    }
}