#if DEBUG
import AppKit
import SwiftUI

@MainActor
enum TourCapture {
    private static let argument = "--tour-capture"
    private static var delegate: TourCaptureDelegate?

    static func outputDirectory(in arguments: [String]) -> URL? {
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
    }

    static func run(outputDirectory: URL) -> Never {
        let delegate = TourCaptureDelegate(outputDirectory: outputDirectory)
        self.delegate = delegate
        NSApplication.shared.delegate = delegate
        NSApplication.shared.run()
        exit(EXIT_SUCCESS)
    }
}

private enum TourModal {
    case smartPlaylist
    case diskHealth
}

@MainActor
@Observable
private final class TourStage {
    var modal: TourModal?
}

private struct TourWindowView: View {
    static let size = CGSize(width: 1180, height: 780)

    let appState: AppState
    let stage: TourStage

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(Color(red: 1.0, green: 0.373, blue: 0.341)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 0.996, green: 0.737, blue: 0.180)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 0.157, green: 0.784, blue: 0.251)).frame(width: 12, height: 12)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 38)

            MainContentView(appState: appState)
        }
        .overlay {
            if let modal = stage.modal {
                ZStack {
                    Color.black.opacity(0.45)
                    modalView(modal)
                        .background(Color(nsColor: .windowBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.modalRadius, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
                }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, .dark)
        .environment(\.appearsActive, true)
    }

    @ViewBuilder
    private func modalView(_ modal: TourModal) -> some View {
        switch modal {
        case .smartPlaylist: NewSmartPlaylistModalView(appState: appState)
        case .diskHealth: DiskHealthInspectorModalView(appState: appState)
        }
    }
}

private final class TourWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

@MainActor
private final class TourCaptureDelegate: NSObject, NSApplicationDelegate {
    private struct Scene {
        let name: String
        let prepare: (AppState, TourStage) -> Void
    }

    private let outputDirectory: URL
    private let appState = AppState(detector: iPodDetector(monitorsVolumes: false))
    private let stage = TourStage()
    private var window: NSWindow?

    private let scenes = [
        Scene(name: "songs") { state, _ in
            state.selectedTab = .allSongs
            state.displayMode = .table
        },
        Scene(name: "albums") { state, _ in
            state.selectedTab = .albums
            state.displayMode = .grid
        },
        Scene(name: "album") { state, _ in
            guard let album = state.albumsList.first(where: { $0.title == "Paper Lanterns" }) else { return }
            state.openAlbum(album)
            state.displayMode = .table
        },
        Scene(name: "artists") { state, _ in
            state.selectedTab = .artists
            state.selectedArtist = "Neon Meridian"
        },
        Scene(name: "playlists") { state, _ in
            state.selectedTab = .playlists
            state.displayMode = .grid
        },
        Scene(name: "smart-playlist") { state, stage in
            state.selectedTab = .playlists
            stage.modal = .smartPlaylist
        },
        Scene(name: "podcasts") { state, _ in
            state.selectedTab = .podcasts
        },
        Scene(name: "audiobooks") { state, _ in
            state.selectedTab = .audiobooks
            state.displayMode = .grid
        },
        Scene(name: "videos") { state, _ in
            state.selectedTab = .videos
            state.displayMode = .grid
        },
        Scene(name: "disk-health") { state, stage in
            state.selectedTab = .allSongs
            state.displayMode = .table
            stage.modal = .diskHealth
        },
        Scene(name: "settings") { state, _ in
            state.selectedTab = .settings
            state.selectedSettingsTab = .maintenance
        }
    ]

    init(outputDirectory: URL) {
        self.outputDirectory = outputDirectory
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let localization = LocalizationManager.shared
        let savedLanguage = localization.language
        localization.language = .english

        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: .darkAqua)

        let window = TourWindow(
            contentRect: NSRect(origin: .zero, size: TourWindowView.size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = NSHostingController(rootView: TourWindowView(appState: appState, stage: stage))
        window.setContentSize(TourWindowView.size)
        window.center()
        window.orderFrontRegardless()
        self.window = window

        Task {
            let succeeded = await captureScenes(in: window)
            localization.language = savedLanguage
            exit(succeeded ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    private func captureScenes(in window: NSWindow) async -> Bool {
        do {
            let mountPath = outputDirectory.appendingPathComponent("device", isDirectory: true)
            try FileManager.default.createDirectory(at: mountPath, withIntermediateDirectories: true)
            TourLibrary.install(in: appState, mountPath: mountPath)
            showPlayer()
            try await Task.sleep(for: .seconds(1))

            for scene in scenes {
                appState.clearFilters()
                stage.modal = nil
                appState.sortField = .title
                scene.prepare(appState, stage)
                try await Task.sleep(for: .milliseconds(900))
                window.displayIfNeeded()
                try capture(window, to: outputDirectory.appendingPathComponent("\(scene.name)-001.png"))
            }
            return true
        } catch {
            FileHandle.standardError.write(Data("Tour capture failed: \(error)\n".utf8))
            return false
        }
    }

    private func showPlayer() {
        guard let track = appState.activeTracks.first(where: { $0.title == "Glasshouse" }) else { return }
        appState.player.currentTrack = track
        appState.player.duration = Double(track.durationMs) / 1000
        appState.player.currentTime = appState.player.duration * 0.38
        appState.player.isPlaying = true
        appState.player.isVisible = true
    }

    private func capture(_ window: NSWindow, to url: URL) throws {
        guard let image = WindowSnapshot.image(of: window),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: url)
    }
}

@MainActor
private enum WindowSnapshot {
    private typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    static func image(of window: NSWindow) -> CGImage? {
        guard let framework = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY),
              let symbol = dlsym(framework, "CGWindowListCreateImage") else { return nil }
        let createImage = unsafeBitCast(symbol, to: CreateImage.self)
        let options = CGWindowListOption.optionIncludingWindow.rawValue
        let imageOptions = CGWindowImageOption([.boundsIgnoreFraming, .bestResolution]).rawValue
        return createImage(.null, options, UInt32(window.windowNumber), imageOptions)?.takeRetainedValue()
    }
}
#endif
