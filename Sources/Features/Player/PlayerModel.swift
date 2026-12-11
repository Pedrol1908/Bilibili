import AVFoundation
import Combine
import SwiftUI

final class PlayerModel: ObservableObject {
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var isReady = false

    let videoPlayer = AVPlayer()
    let pip = PiPManager()

    private let audioPlayer = AVPlayer()
    private var timeObserver: Any?
    private var audioItem: AVPlayerItem?

    init() {
        videoPlayer.actionAtItemEnd = .pause
        audioPlayer.actionAtItemEnd = .pause
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
        installObserver()
    }

    deinit {
        if let observer = timeObserver {
            videoPlayer.removeTimeObserver(observer)
        }
    }

    func attach(layer: AVPlayerLayer) {
        pip.attach(layer: layer)
    }

    func load(video: URL, audio: URL?) {
        videoPlayer.replaceCurrentItem(with: AVPlayerItem(url: video))
        videoPlayer.isMuted = audio != nil
        if let audio {
            let item = AVPlayerItem(url: audio)
            audioItem = item
            audioPlayer.replaceCurrentItem(with: item)
            audioPlayer.isMuted = false
        } else {
            audioItem = nil
            audioPlayer.replaceCurrentItem(with: nil)
            videoPlayer.isMuted = false
        }
        isReady = true
    }

    func play() {
        videoPlayer.play()
        if audioItem != nil { audioPlayer.play() }
        isPlaying = true
    }

    func pause() {
        videoPlayer.pause()
        audioPlayer.pause()
        isPlaying = false
    }

    func toggle() {
        if isPlaying { pause() } else { play() }
    }

    func seek(_ seconds: Double) {
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        videoPlayer.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        audioPlayer.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = seconds
    }

    func stop() {
        pause()
        videoPlayer.replaceCurrentItem(with: nil)
        audioPlayer.replaceCurrentItem(with: nil)
        audioItem = nil
        isReady = false
    }

    private func installObserver() {
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = videoPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            let seconds = time.seconds
            if seconds.isFinite { self.currentTime = seconds }
            if let item = self.videoPlayer.currentItem {
                let total = item.duration.seconds
                if total.isFinite && total > 0 { self.duration = total }
            }
            if self.audioItem != nil {
                let drift = self.audioPlayer.currentTime().seconds - seconds
                if abs(drift) > 0.25 {
                    self.audioPlayer.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
                }
                if self.videoPlayer.rate > 0 && self.audioPlayer.rate == 0 {
                    self.audioPlayer.play()
                }
            }
        }
    }
}

struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer
    var onLayer: ((AVPlayerLayer) -> Void)?

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.player = player
        onLayer?(view.playerLayer)
        return view
    }

    func updateUIView(_ uiView: PlayerLayerView, context: Context) {
        uiView.player = player
    }
}

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var player: AVPlayer? {
        get { playerLayer.player }
        set {
            playerLayer.player = newValue
            playerLayer.videoGravity = .resizeAspect
        }
    }
}
