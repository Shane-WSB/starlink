import AVKit
import SwiftUI

final class LiveVideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var video: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct LivePreview: UIViewRepresentable {
    let display: LiveVideoView
    func makeUIView(context: Context) -> LiveVideoView { display }
    func updateUIView(_ uiView: LiveVideoView, context: Context) {}
}

@MainActor
final class FloatingMonitor: NSObject, ObservableObject, @MainActor AVPictureInPictureControllerDelegate {
    @Published var style = DashboardStyle() {
        didSet {
            guard style != oldValue else { return }
            style.save()
            // Keep the playing clip and replace any queued clip with the new style.
            for item in player.items().dropFirst() { player.remove(item) }
        }
    }
    let display = LiveVideoView()
    @Published private(set) var running = false
    @Published private(set) var active = false
    @Published var failure: String?
    private var controller: AVPictureInPictureController?
    private var renderTask: Task<Void, Never>?
    private let player = AVQueuePlayer()

    func toggle(feed: Feed) {
        if let controller, controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
            return
        }
        guard !running else { return }
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            failure = "Picture in Picture is unavailable on this device."
            return
        }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)
            try audio.setActive(true)
        } catch {
            failure = error.localizedDescription
            return
        }
        running = true
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        display.video.player = player
        guard let pip = AVPictureInPictureController(playerLayer: display.video) else {
            finish("Picture in Picture is unavailable.")
            return
        }
        pip.delegate = self
        pip.requiresLinearPlayback = true
        controller = pip
        renderTask = Task { [weak self, weak feed] in
            let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: directory) }
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                var queued: [URL] = []
                var started = false
                let deadline = Date().addingTimeInterval(10)
                while !Task.isCancelled, let self {
                    if self.player.status == .failed || self.player.currentItem?.status == .failed {
                        throw self.player.error ?? self.player.currentItem?.error ?? DishError.unavailable
                    }
                    if self.player.items().isEmpty
                        || (self.player.items().count == 1 && self.player.currentTime().seconds > 0.65)
                    {
                        let url = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
                        let reading = feed?.current.flatMap { Date().timeIntervalSince($0.readAt) < 10 ? $0 : nil }
                        let renderedStyle = self.style
                        try await CompactDashboard.clip(
                            reading, style: renderedStyle, notice: reading == nil ? nil : feed?.notice, at: url)
                        if renderedStyle != self.style {
                            try? FileManager.default.removeItem(at: url)
                            continue
                        }
                        try Task.checkCancellation()
                        let needsPlay = self.player.items().isEmpty
                        self.player.insert(AVPlayerItem(url: url), after: nil)
                        if needsPlay { self.player.play() }
                        queued.append(url)
                        if queued.count > 3 { try? FileManager.default.removeItem(at: queued.removeFirst()) }
                    }
                    if !started && pip.isPictureInPicturePossible && self.display.video.isReadyForDisplay {
                        started = true
                        pip.startPictureInPicture()
                    }
                    if !self.active && Date() > deadline {
                        self.finish(
                            "tvOS couldn’t start Picture in Picture. Close any other floating video and try again."
                        )
                        return
                    }
                    try await Task.sleep(for: .milliseconds(started ? 200 : 100))
                }
            } catch {
                if !Task.isCancelled { self?.finish("Video unavailable. " + error.localizedDescription) }
            }
        }
    }

    private func finish(_ message: String? = nil) {
        renderTask?.cancel()
        renderTask = nil
        active = false
        running = false
        controller?.delegate = nil
        controller = nil
        player.pause()
        player.removeAllItems()
        display.video.player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        failure = message
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        active = true
    }
    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) { finish() }
    func pictureInPictureController(
        _ controller: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error
    ) { finish(error.localizedDescription) }
    func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler:
            @escaping (Bool) -> Void
    ) { completionHandler(true) }
}
