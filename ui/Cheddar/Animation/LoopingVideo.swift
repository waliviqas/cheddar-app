import AVFoundation
import SwiftUI

/*
This view's only job is: play a video that ships inside the app over and over, with no sound and no controls.
*/
struct LoopingVideo: UIViewRepresentable {
    let name: String   // an .mp4 in the app

    func makeUIView(context: Context) -> PlayerView {
        PlayerView(url: Bundle.main.url(forResource: name, withExtension: "mp4"))
    }

    func updateUIView(_ view: PlayerView, context: Context) {}

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        private let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?

        init(url: URL?) {
            super.init(frame: .zero)
            guard let url else { return }
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            player.isMuted = true
            let playerLayer = layer as! AVPlayerLayer
            playerLayer.player = player
            playerLayer.videoGravity = .resizeAspectFill
            player.play()
        }

        required init?(coder: NSCoder) { return nil }
    }
}
