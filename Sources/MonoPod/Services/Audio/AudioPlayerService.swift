import Foundation
import AVFoundation
import Combine

@MainActor
public final class AudioPlayerService: ObservableObject {
    public static let shared = AudioPlayerService()

    @Published public var currentTrack: iPodTrack? = nil
    @Published public var isPlaying: Bool = false
    @Published public var currentTime: Double = 0.0
    @Published public var duration: Double = 0.0
    private let volumePrefKey = "monopod_audio_preview_volume"

    @Published public var volume: Float = 1.0 {
        didSet {
            player?.volume = isMuted ? 0.0 : volume
            UserDefaults.standard.set(volume, forKey: volumePrefKey)
        }
    }
    @Published public var isMuted: Bool = false {
        didSet {
            player?.volume = isMuted ? 0.0 : volume
        }
    }
    @Published public var queue: [iPodTrack] = []
    @Published public var queueIndex: Int = 0
    @Published public var playbackError: String? = nil
    @Published public var isVisible: Bool = false
    @Published public var isSeeking: Bool = false
    @Published public var playbackRate: Float = 1.0

    public var onBookmarkUpdated: ((_ trackID: UInt32, _ positionMs: Int) -> Void)?

    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var endObserverToken: NSObjectProtocol?
    private var currentMountPath: URL?

    public init() {
        if let saved = UserDefaults.standard.object(forKey: volumePrefKey) as? Float {
            self.volume = saved
        } else {
            self.volume = 0.8
        }
    }

    nonisolated public static func resolveFilePath(ipodPath: String, mountPath: URL) -> URL? {
        guard !ipodPath.isEmpty else { return nil }
        let separators = CharacterSet(charactersIn: ":/\\")
        let components = ipodPath.components(separatedBy: separators).filter { !$0.isEmpty }
        guard !components.isEmpty else { return nil }

        var url = mountPath
        for component in components {
            url = url.appendingPathComponent(component)
        }

        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }

        var current = mountPath
        for comp in components {
            guard let contents = try? FileManager.default.contentsOfDirectory(atPath: current.path) else {
                return nil
            }
            if let matched = contents.first(where: { $0.caseInsensitiveCompare(comp) == .orderedSame }) {
                current = current.appendingPathComponent(matched)
            } else {
                return nil
            }
        }

        return FileManager.default.fileExists(atPath: current.path) ? current : nil
    }

    public func play(track: iPodTrack, inQueue: [iPodTrack] = [], mountPath: URL?) {
        if let current = currentTrack, current.id == track.id, player != nil {
            togglePlayPause()
            return
        }

        guard let mountPath else {
            playbackError = "iPod not connected"
            return
        }

        currentMountPath = mountPath

        guard let fileURL = Self.resolveFilePath(ipodPath: track.ipodPath, mountPath: mountPath) else {
            playbackError = "File not found: \(track.title)"
            return
        }

        cleanupPlayer()

        let item = AVPlayerItem(url: fileURL)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.volume = isMuted ? 0.0 : volume

        self.player = newPlayer
        self.currentTrack = track
        self.duration = track.durationMs > 0 ? Double(track.durationMs) / 1000.0 : 0.0
        self.currentTime = 0.0
        self.playbackError = nil
        self.isVisible = true

        if !inQueue.isEmpty {
            self.queue = inQueue
            self.queueIndex = inQueue.firstIndex(where: { $0.id == track.id }) ?? 0
        } else if !queue.contains(where: { $0.id == track.id }) {
            self.queue = [track]
            self.queueIndex = 0
        }

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserverToken = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self, !self.isSeeking else { return }
                self.currentTime = time.seconds
                if let itemDuration = self.player?.currentItem?.duration.seconds, !itemDuration.isNaN, itemDuration > 0 {
                    self.duration = itemDuration
                }
            }
        }

        endObserverToken = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSongEnded()
            }
        }

        if track.bookmarkTimeMs > 0 && (track.durationMs == 0 || track.bookmarkTimeMs < track.durationMs - 2000) {
            let startSec = Double(track.bookmarkTimeMs) / 1000.0
            let cmTime = CMTime(seconds: startSec, preferredTimescale: 600)
            newPlayer.seek(to: cmTime)
            self.currentTime = startSec
        }

        newPlayer.play()
        newPlayer.rate = playbackRate
        self.isPlaying = true
    }

    public func togglePlayPause() {
        guard player != nil else {
            if let current = currentTrack {
                play(track: current, inQueue: queue, mountPath: currentMountPath)
            }
            return
        }

        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    public func pause() {
        saveCurrentBookmark()
        player?.pause()
        isPlaying = false
    }

    public func resume() {
        player?.play()
        player?.rate = playbackRate
        isPlaying = true
    }

    public func stop() {
        saveCurrentBookmark()
        cleanupPlayer()
        currentTrack = nil
        isPlaying = false
        currentTime = 0.0
        duration = 0.0
        isVisible = false
    }

    public func close() {
        stop()
    }

    public func seek(to seconds: Double) {
        let clamped = max(0.0, min(duration, seconds))
        currentTime = clamped
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        isSeeking = true
        player?.seek(to: cmTime) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSeeking = false
                if self.isPlaying {
                    self.player?.rate = self.playbackRate
                }
                self.saveCurrentBookmark()
            }
        }
    }

    public func setPlaybackRate(_ rate: Float) {
        self.playbackRate = rate
        if isPlaying {
            player?.rate = rate
        }
    }

    public func togglePlaybackRate() {
        if abs(playbackRate - 1.0) < 0.01 {
            setPlaybackRate(2.0)
        } else {
            setPlaybackRate(1.0)
        }
    }

    public func saveCurrentBookmark() {
        guard let track = currentTrack, track.rememberPlaybackPosition else { return }
        let currentMs = Int(currentTime * 1000.0)
        onBookmarkUpdated?(track.id, currentMs)
    }

    public func skip(by deltaSeconds: Double) {
        seek(to: currentTime + deltaSeconds)
    }

    public func nextTrack() {
        guard !queue.isEmpty else { return }
        saveCurrentBookmark()
        let nextIdx = queueIndex + 1
        if nextIdx < queue.count {
            play(track: queue[nextIdx], inQueue: queue, mountPath: currentMountPath)
        } else {
            seek(to: 0.0)
            pause()
        }
    }

    public func previousTrack() {
        if currentTime > 3.0 {
            seek(to: 0.0)
            return
        }
        guard !queue.isEmpty else { return }
        saveCurrentBookmark()
        let prevIdx = queueIndex - 1
        if prevIdx >= 0 {
            play(track: queue[prevIdx], inQueue: queue, mountPath: currentMountPath)
        } else {
            seek(to: 0.0)
        }
    }

    public func toggleMute() {
        isMuted.toggle()
    }

    private func handleSongEnded() {
        if let current = currentTrack, current.rememberPlaybackPosition {
            onBookmarkUpdated?(current.id, 0)
        }
        let nextIdx = queueIndex + 1
        if nextIdx < queue.count {
            // Avoid calling saveCurrentBookmark() via nextTrack() since the finished track's bookmark was just reset to 0.
            play(track: queue[nextIdx], inQueue: queue, mountPath: currentMountPath)
        } else {
            seek(to: 0.0)
            pause()
        }
    }

    private func cleanupPlayer() {
        if let timeObserverToken {
            player?.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
        if let endObserverToken {
            NotificationCenter.default.removeObserver(endObserverToken)
            self.endObserverToken = nil
        }
        player?.pause()
        player = nil
    }

    public var formattedCurrentTime: String {
        formatTime(currentTime)
    }

    public var formattedRemainingTime: String {
        let remaining = max(0.0, duration - currentTime)
        return "-\(formatTime(remaining))"
    }

    public var formattedDuration: String {
        formatTime(duration)
    }

    private func formatTime(_ seconds: Double) -> String {
        guard !seconds.isNaN && !seconds.isInfinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }
}
