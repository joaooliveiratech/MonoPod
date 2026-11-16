import SwiftUI
import AVKit

public struct VideoPlayerView: NSViewRepresentable {
    public let player: AVPlayer
    public var showsInlineControls: Bool

    public init(player: AVPlayer, showsInlineControls: Bool = true) {
        self.player = player
        self.showsInlineControls = showsInlineControls
    }

    public func makeNSView(context: Context) -> AVPlayerView {
        let playerView = AVPlayerView()
        playerView.player = player
        playerView.controlsStyle = showsInlineControls ? .inline : .none
        playerView.showsFullScreenToggleButton = true
        playerView.showsFrameSteppingButtons = true
        playerView.showsSharingServiceButton = false
        playerView.allowsPictureInPicturePlayback = true
        return playerView
    }

    public func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player != player {
            nsView.player = player
        }
        nsView.controlsStyle = showsInlineControls ? .inline : .none
    }

    public static func dismantleNSView(_ nsView: AVPlayerView, coordinator: ()) {
        nsView.player?.pause()
        nsView.player = nil
    }
}
