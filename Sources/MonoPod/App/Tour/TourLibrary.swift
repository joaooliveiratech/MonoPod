#if DEBUG
import AppKit
import SwiftUI

@MainActor
enum TourLibrary {
    private struct Album {
        let title: String
        let artist: String
        let genre: String
        let year: Int
        let format: String
        let tracks: [String]
    }

    private static let albums = [
        Album(title: "Paper Lanterns", artist: "Aurora Vale", genre: "Indie Pop", year: 2021, format: "alac",
              tracks: ["Glasshouse", "Paper Lanterns", "Harbor Lights", "Slow Orbit", "Little Weather"]),
        Album(title: "Night Swim", artist: "Aurora Vale", genre: "Indie Pop", year: 2024, format: "alac",
              tracks: ["Undertow", "Night Swim", "Salt and Neon", "Low Tide"]),
        Album(title: "Copper Sky", artist: "The Foxglove Trio", genre: "Jazz", year: 2018, format: "alac",
              tracks: ["Copper Sky", "Brushes at Dawn", "Third Avenue Rain", "Blue Ledger"]),
        Album(title: "Static Gardens", artist: "Neon Meridian", genre: "Electronic", year: 2022, format: "aac",
              tracks: ["Boot Sequence", "Static Gardens", "Voltage Bloom", "Afterimage", "Phase Two"]),
        Album(title: "Long Way Home", artist: "Miles Hartwell", genre: "Folk", year: 2016, format: "mp3",
              tracks: ["Gravel Road", "Long Way Home", "Kitchen Radio", "October Fields"]),
        Album(title: "Tidal Memory", artist: "Oceana Drift", genre: "Ambient", year: 2020, format: "alac",
              tracks: ["Tidal Memory", "Shoreline Theory", "Deep Current"]),
        Album(title: "Concrete Bloom", artist: "Kasa Verde", genre: "Hip-Hop", year: 2023, format: "aac",
              tracks: ["Rooftop Season", "Concrete Bloom", "Corner Store", "Second Shift"]),
        Album(title: "Velvet Circuit", artist: "Neon Meridian", genre: "Electronic", year: 2019, format: "aac",
              tracks: ["Velvet Circuit", "Mirrorball", "Night Compiler"]),
        Album(title: "Winter Letters", artist: "Ines Calder", genre: "Classical", year: 2015, format: "alac",
              tracks: ["Letter I: Snowfall", "Letter II: Embers", "Letter III: Thaw"]),
        Album(title: "Saturday Engine", artist: "The Rusty Pilots", genre: "Rock", year: 2012, format: "mp3",
              tracks: ["Saturday Engine", "Two Lane Fever", "Loose Change", "Last Encore"])
    ]

    private static let audiobooks: [(title: String, author: String, hours: Double, progress: Double)] = [
        ("The Cartographer's Daughter", "Elena Marsh", 11.4, 0.62),
        ("A Brief Theory of Silence", "Tomas Reyl", 7.2, 0.18),
        ("Harbor of Small Hours", "June Okafor", 9.8, 0),
        ("The Clockmaker's Atlas", "Edmund Vale", 13.1, 0.41),
        ("Seven Quiet Winters", "Marta Lindqvist", 8.6, 0),
        ("Orchard Street", "Daniel Prior", 6.5, 0.87)
    ]

    private static let podcasts: [(show: String, author: String, episodes: [String])] = [
        ("Click Wheel Stories", "Retro Hardware Club", ["The Scroll That Changed Music", "Batteries, Clips and Patience", "Flash Mods Explained"]),
        ("Signal & Noise", "Dana Whitlock", ["Listening Slowly", "The Loudness Question", "Rooms That Sing"]),
        ("Field Recordings", "North Loop Audio", ["Rain on Tin", "A Market at Dawn"]),
        ("Tiny Databases", "Ravi Menon", ["Bytes in Order", "Checksums for Humans", "Little Endian, Big Feelings"]),
        ("Morning Kernel", "Studio Kernel", ["Boot Order", "Quiet Interrupts"])
    ]

    private static let videos: [(title: String, detail: String, mediaType: UInt32, minutes: Int)] = [
        ("The Last Lighthouse", "Mira Solano", 0x02, 108),
        ("Paper Planets", "Jonah Reed", 0x02, 94),
        ("Midnight Ferry", "Ada Kessler", 0x02, 121),
        ("A Quiet Orbit", "Leon Baptiste", 0x02, 102),
        ("Pilot", "Harbor Street", 0x40, 47),
        ("The Long Shift", "Harbor Street", 0x40, 44),
        ("Glasshouse (Official Video)", "Aurora Vale", 0x20, 4),
        ("Voltage Bloom (Live)", "Neon Meridian", 0x20, 6)
    ]

    static func install(in appState: AppState, mountPath: URL) {
        var tracks: [iPodTrack] = []
        var covers: [(track: iPodTrack, title: String, symbol: String, aspectRatio: CGFloat)] = []

        func append(_ track: iPodTrack, cover: (title: String, symbol: String, aspectRatio: CGFloat)?) {
            var track = track
            track.id = UInt32(tracks.count + 1)
            tracks.append(track)
            if let cover {
                covers.append((track, cover.title, cover.symbol, cover.aspectRatio))
            }
        }

        for album in albums {
            for (index, title) in album.tracks.enumerated() {
                let isLossless = album.format == "alac"
                let duration = 168_000 + (title.unicodeScalars.reduce(0) { $0 + Int($1.value) } * 137) % 130_000
                append(iPodTrack(
                    title: title,
                    artist: album.artist,
                    album: album.title,
                    genre: album.genre,
                    year: album.year,
                    trackNumber: index + 1,
                    totalTracks: album.tracks.count,
                    bitrate: isLossless ? 921 : (album.format == "aac" ? 256 : 320),
                    durationMs: duration,
                    fileSize: UInt32(duration / 1000 * (isLossless ? 115_000 : 36_000)),
                    fileFormat: album.format,
                    playCount: (duration / 1000) % 57,
                    rating: 60 + (index % 3) * 20,
                    hasLyrics: index.isMultiple(of: 2)
                ), cover: index == 0 ? (album.title, "", 1) : nil)
            }
        }

        for book in audiobooks {
            let duration = Int(book.hours * 3_600_000)
            append(iPodTrack(
                title: book.title,
                artist: book.author,
                album: book.title,
                genre: "Audiobook",
                bitrate: 64,
                durationMs: duration,
                fileSize: UInt32(book.hours * 29_000_000),
                fileFormat: "m4b",
                mediaType: 0x08,
                bookmarkTimeMs: Int(Double(duration) * book.progress)
            ), cover: (book.title, "book.closed", 1))
        }

        for podcast in podcasts {
            for (index, episode) in podcast.episodes.enumerated() {
                append(iPodTrack(
                    title: episode,
                    artist: podcast.author,
                    album: podcast.show,
                    genre: "Podcast",
                    year: 2026,
                    bitrate: 128,
                    durationMs: (28 + index * 9) * 60_000,
                    fileSize: UInt32((28 + index * 9) * 960_000),
                    mediaType: 0x04,
                    videoDescription: "Episode \(podcast.episodes.count - index)",
                    isUnplayed: index == 0
                ), cover: index == 0 ? (podcast.show, "waveform", 1) : nil)
            }
        }

        for video in videos {
            let isShow = video.mediaType == 0x40
            append(iPodTrack(
                title: video.title,
                artist: video.detail,
                album: "",
                year: 2024,
                durationMs: video.minutes * 60_000,
                fileSize: UInt32(video.minutes * 11_000_000),
                fileFormat: "m4v",
                movieFlag: 1,
                mediaType: video.mediaType,
                seasonNumber: isShow ? 1 : 0,
                episodeNumber: isShow ? (video.title == "Pilot" ? 1 : 2) : 0,
                tvShow: isShow ? video.detail : ""
            ), cover: (isShow ? video.detail : video.title, "", video.mediaType == 0x20 ? 16.0 / 9.0 : 2.0 / 3.0))
        }

        func ids(where matches: (iPodTrack) -> Bool) -> [UInt32] {
            tracks.filter { $0.mediaType == 0x01 && matches($0) }.map(\.id)
        }

        let playlists = [
            iPodPlaylist(id: 900, name: "iPod", isMaster: true, trackIDs: tracks.map(\.id)),
            iPodPlaylist(id: 901, name: "Late Night Drive", trackIDs: ids { $0.genre == "Electronic" }, playlistDescription: "Neon, bass and empty roads"),
            iPodPlaylist(id: 902, name: "Sunday Coffee", trackIDs: ids { $0.genre == "Jazz" || $0.genre == "Folk" }, playlistDescription: "Slow mornings"),
            iPodPlaylist(id: 903, name: "Lossless Only", trackIDs: ids { $0.fileFormat == "alac" }, playlistDescription: "Every ALAC track on the iPod", isSmart: true),
            iPodPlaylist(id: 904, name: "Deep Focus", trackIDs: ids { $0.genre == "Ambient" || $0.genre == "Classical" }, playlistDescription: "No lyrics, no distractions"),
            iPodPlaylist(id: 905, name: "Road Trip", trackIDs: ids { $0.genre == "Rock" || $0.genre == "Hip-Hop" }, playlistDescription: "Windows down")
        ]

        appState.detector.selectedDevice = iPodDevice(
            name: "Weekend iPod",
            mountPath: mountPath,
            modelName: "iPod Classic (160GB)",
            modelNumber: "MC297",
            generation: "7th Generation (Late 2009)",
            totalSpaceBytes: 256_000_000_000,
            freeSpaceBytes: 148_000_000_000,
            library: iPodLibrary(tracks: tracks, playlists: playlists)
        )
        appState.diskDiagnosticReport = DiskDiagnosticReport(
            volumeMountPath: mountPath,
            deviceModel: "iFlash Solo",
            storageTechnology: .flashMod,
            totalBytes: 256_000_000_000,
            freeBytes: 148_000_000_000,
            healthStatus: .healthy,
            smartAttributes: DiskSmartAttributes(powerOnHours: 412, temperatureCelsius: 31, startStopCycles: 980),
            surfaceScanResult: DiskSurfaceScanResult(
                totalBlocksTested: 64,
                badBlocksCount: 0,
                averageLatencyMs: 1.8,
                maxLatencyMs: 4.1,
                readSpeedMBps: 27.4,
                durationSeconds: 3.2,
                passed: true
            )
        )

        for (index, cover) in covers.enumerated() {
            let renderer = ImageRenderer(content: TourCover(
                title: cover.title,
                symbol: cover.symbol,
                seed: index,
                aspectRatio: cover.aspectRatio
            ))
            renderer.scale = 2
            guard let image = renderer.nsImage else { continue }
            appState.artworkCache.keepInMemory(image, for: cover.track)
        }
    }
}

private struct TourCover: View {
    let title: String
    let symbol: String
    let seed: Int
    let aspectRatio: CGFloat

    private var hue: Double {
        (Double(seed) * 0.381966).truncatingRemainder(dividingBy: 1)
    }

    var body: some View {
        let size = CGSize(width: 240 * min(aspectRatio, 1.6), height: 240)
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [
                    Color(hue: hue, saturation: 0.62, brightness: 0.86),
                    Color(hue: (hue + 0.14).truncatingRemainder(dividingBy: 1), saturation: 0.78, brightness: 0.36)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            pattern(in: size)

            VStack(alignment: .leading, spacing: 6) {
                if !symbol.isEmpty {
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 22, weight: .heavy, design: seed.isMultiple(of: 2) ? .rounded : .serif))
                    .lineLimit(3)
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    @ViewBuilder
    private func pattern(in size: CGSize) -> some View {
        switch seed % 4 {
        case 0:
            ForEach(0..<5, id: \.self) { ring in
                Circle()
                    .stroke(.white.opacity(0.22), lineWidth: 7)
                    .frame(width: CGFloat(50 + ring * 46))
                    .position(x: size.width * 0.72, y: size.height * 0.3)
            }
        case 1:
            Circle()
                .fill(.white.opacity(0.85))
                .frame(width: 84)
                .position(x: size.width * 0.66, y: size.height * 0.32)
            Rectangle()
                .fill(.black.opacity(0.28))
                .frame(height: size.height * 0.5)
        case 2:
            ForEach(0..<9, id: \.self) { bar in
                Capsule()
                    .fill(.white.opacity(0.28))
                    .frame(width: 10, height: CGFloat(36 + (bar * 53 + seed * 17) % 96))
                    .position(x: size.width * (0.12 + CGFloat(bar) * 0.095), y: size.height * 0.34)
            }
        default:
            ForEach(0..<4, id: \.self) { tile in
                RoundedRectangle(cornerRadius: 18)
                    .fill(.white.opacity(0.14))
                    .frame(width: 116, height: 116)
                    .rotationEffect(.degrees(Double(tile) * 21))
                    .position(x: size.width * 0.68, y: size.height * 0.32)
            }
        }
    }
}
#endif
