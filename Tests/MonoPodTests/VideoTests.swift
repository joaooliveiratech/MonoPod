import Testing
import Foundation
@testable import MonoPod

@Suite("VideoTests")
struct VideoTests {

    @Test("iPod hardware profiles correctly identify video capabilities")
    func testHardwareVideoCapabilities() {
        // Classic 6G/7G (640x480)
        let classicProfile = iPodHardwareDatabase.profile(modelNumStr: "MB564")
        #expect(classicProfile.supportsVideo == true)
        #expect(classicProfile.maxVideoResolution?.width == 640)
        #expect(classicProfile.maxVideoResolution?.height == 480)

        // Video 5G/5.5G (640x480)
        let video5GProfile = iPodHardwareDatabase.profile(modelNumStr: "MA446")
        #expect(video5GProfile.supportsVideo == true)
        #expect(video5GProfile.maxVideoResolution?.width == 640)
        #expect(video5GProfile.maxVideoResolution?.height == 480)

        // Nano 3G (320x240)
        let nano3GProfile = iPodHardwareDatabase.profile(modelNumStr: "MB249")
        #expect(nano3GProfile.supportsVideo == true)
        #expect(nano3GProfile.maxVideoResolution?.width == 320)
        #expect(nano3GProfile.maxVideoResolution?.height == 240)

        // Nano 5G (320x240)
        let nano5GProfile = iPodHardwareDatabase.profile(modelNumStr: "MC027")
        #expect(nano5GProfile.supportsVideo == true)
        #expect(nano5GProfile.maxVideoResolution?.width == 320)
        #expect(nano5GProfile.maxVideoResolution?.height == 240)

        // Nano 1G (No video)
        let nano1GProfile = iPodHardwareDatabase.profile(modelNumStr: "MA350")
        #expect(nano1GProfile.supportsVideo == false)
        #expect(nano1GProfile.maxVideoResolution == nil)

        // Shuffle 1G (No video)
        let shuffleProfile = iPodHardwareDatabase.profile(modelNumStr: "M9724")
        #expect(shuffleProfile.supportsVideo == false)
        #expect(shuffleProfile.maxVideoResolution == nil)
    }

    @Test("Aspect fit dimensions calculations and even-dimension constraints")
    func testAspectFitDimensions() {
        // 16:9 1080p fit into 640x480 -> 640x360
        let dim1 = VideoConverterService.calculateAspectFitDimensions(
            sourceWidth: 1920,
            sourceHeight: 1080,
            maxWidth: 640,
            maxHeight: 480
        )
        #expect(dim1.width == 640)
        #expect(dim1.height == 360)
        #expect(dim1.width % 2 == 0)
        #expect(dim1.height % 2 == 0)

        // 16:9 fit into Nano 320x240 -> 320x180
        let dim2 = VideoConverterService.calculateAspectFitDimensions(
            sourceWidth: 1920,
            sourceHeight: 1080,
            maxWidth: 320,
            maxHeight: 240
        )
        #expect(dim2.width == 320)
        #expect(dim2.height == 180)
        #expect(dim2.width % 2 == 0)
        #expect(dim2.height % 2 == 0)

        // 4:3 fit into 640x480 -> 640x480
        let dim3 = VideoConverterService.calculateAspectFitDimensions(
            sourceWidth: 640,
            sourceHeight: 480,
            maxWidth: 640,
            maxHeight: 480
        )
        #expect(dim3.width == 640)
        #expect(dim3.height == 480)

        // Odd source dimension: 1920x803 (2.39:1 scope)
        let dim4 = VideoConverterService.calculateAspectFitDimensions(
            sourceWidth: 1920,
            sourceHeight: 803,
            maxWidth: 640,
            maxHeight: 480
        )
        #expect(dim4.width <= 640)
        #expect(dim4.height <= 480)
        #expect(dim4.width % 2 == 0)
        #expect(dim4.height % 2 == 0)
    }

    @Test("Roundtrip serialization and parsing of iTunesDB video flags and MHODs")
    func testVideoSerializationRoundtrip() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let tvShowTrack = iPodTrack(
            id: 101,
            title: "Stress Relief",
            artist: "The Office",
            album: "The Office, Season 5",
            genre: "TV Shows",
            composer: "",
            year: 2009,
            trackNumber: 14,
            totalTracks: 26,
            discNumber: 5,
            totalDiscs: 5,
            bitrate: 1500,
            sampleRate: 44100,
            durationMs: 2520000,
            fileSize: 450000000,
            ipodPath: ":iPod_Control:Music:F02:OFFC.m4v",
            fileFormat: "m4v",
            dateAdded: Date(),
            artworkID: 1,
            artworkCount: 1,
            movieFlag: 1,
            mediaType: VideoKind.tvShow.rawValue,
            seasonNumber: 5,
            episodeNumber: 14,
            tvShow: "The Office",
            tvEpisode: "Stress Relief",
            tvNetwork: "NBC",
            videoDescription: "Dwight stages a fire drill that goes horribly wrong."
        )

        let movieTrack = iPodTrack(
            id: 102,
            title: "Inception",
            artist: "Filme",
            album: "Filmes",
            genre: "Movie",
            composer: "",
            year: 2010,
            trackNumber: 1,
            totalTracks: 1,
            discNumber: 1,
            totalDiscs: 1,
            bitrate: 1500,
            sampleRate: 44100,
            durationMs: 8880000,
            fileSize: 1200000000,
            ipodPath: ":iPod_Control:Music:F03:INCP.m4v",
            fileFormat: "m4v",
            dateAdded: Date(),
            artworkID: 1,
            artworkCount: 1,
            movieFlag: 1,
            mediaType: VideoKind.movie.rawValue,
            seasonNumber: 0,
            episodeNumber: 0,
            tvShow: "",
            tvEpisode: "",
            tvNetwork: "",
            videoDescription: "A thief who steals corporate secrets through dream-sharing technology."
        )

        let musicVideoTrack = iPodTrack(
            id: 103,
            title: "Thriller",
            artist: "Michael Jackson",
            album: "Thriller",
            genre: "Music Video",
            composer: "Rod Temperton",
            year: 1983,
            trackNumber: 1,
            totalTracks: 1,
            discNumber: 1,
            totalDiscs: 1,
            bitrate: 1500,
            sampleRate: 44100,
            durationMs: 822000,
            fileSize: 150000000,
            ipodPath: ":iPod_Control:Music:F04:THRL.m4v",
            fileFormat: "m4v",
            dateAdded: Date(),
            artworkID: 1,
            artworkCount: 1,
            movieFlag: 1,
            mediaType: VideoKind.musicVideo.rawValue,
            seasonNumber: 0,
            episodeNumber: 0,
            tvShow: "",
            tvEpisode: "",
            tvNetwork: "",
            videoDescription: "Iconic music video directed by John Landis."
        )

        let audioTrack = iPodTrack(
            id: 104,
            title: "Billie Jean",
            artist: "Michael Jackson",
            album: "Thriller",
            genre: "Pop",
            composer: "Michael Jackson",
            year: 1982,
            trackNumber: 6,
            totalTracks: 9,
            bitrate: 320,
            sampleRate: 44100,
            durationMs: 294000,
            fileSize: 11000000,
            ipodPath: ":iPod_Control:Music:F00:BJEN.mp3",
            fileFormat: "mp3",
            movieFlag: 0,
            mediaType: 0x01
        )

        let masterPlaylist = iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [101, 102, 103, 104])

        let originalLib = iPodLibrary(
            tracks: [tvShowTrack, movieTrack, musicVideoTrack, audioTrack],
            playlists: [masterPlaylist],
            dbID: 0x9876543210ABCDEF,
            version: 0x30,
            hashingScheme: 1
        )

        let writer = iTunesDBWriter()
        let binaryData = try writer.write(library: originalLib, firewireID: fwID)

        #expect(binaryData.count > 0)
        #expect(binaryData.prefix(4) == Data("mhbd".utf8))

        let parser = iTunesDBParser()
        let parsedLib = try parser.parse(data: binaryData)

        #expect(parsedLib.tracks.count == 4)

        // TV Show verification
        let parsedTV = try #require(parsedLib.tracks.first(where: { $0.id == 101 }))
        #expect(parsedTV.title == "Stress Relief")
        #expect(parsedTV.isVideo == true)
        #expect(parsedTV.movieFlag == 1)
        #expect(parsedTV.mediaType == 0x40)
        #expect(parsedTV.videoKind == .tvShow)
        #expect(parsedTV.seasonNumber == 5)
        #expect(parsedTV.episodeNumber == 14)
        #expect(parsedTV.tvShow == "The Office")
        #expect(parsedTV.tvEpisode == "Stress Relief")
        #expect(parsedTV.tvNetwork == "NBC")
        #expect(parsedTV.videoDescription == "Dwight stages a fire drill that goes horribly wrong.")

        // Movie verification
        let parsedMovie = try #require(parsedLib.tracks.first(where: { $0.id == 102 }))
        #expect(parsedMovie.title == "Inception")
        #expect(parsedMovie.isVideo == true)
        #expect(parsedMovie.movieFlag == 1)
        #expect(parsedMovie.mediaType == 0x02)
        #expect(parsedMovie.videoKind == .movie)
        #expect(parsedMovie.videoDescription == "A thief who steals corporate secrets through dream-sharing technology.")

        // Music Video verification
        let parsedMV = try #require(parsedLib.tracks.first(where: { $0.id == 103 }))
        #expect(parsedMV.title == "Thriller")
        #expect(parsedMV.isVideo == true)
        #expect(parsedMV.movieFlag == 1)
        #expect(parsedMV.mediaType == 0x20)
        #expect(parsedMV.videoKind == .musicVideo)

        // Audio Track verification
        let parsedAudio = try #require(parsedLib.tracks.first(where: { $0.id == 104 }))
        #expect(parsedAudio.title == "Billie Jean")
        #expect(parsedAudio.isVideo == false)
        #expect(parsedAudio.movieFlag == 0)
        #expect(parsedAudio.mediaType == 0x01)
        #expect(parsedAudio.videoKind == .none)
    }

    @Test("VideoKind and VideoFilter model properties")
    func testVideoModels() {
        #expect(VideoKind.none.rawValue == 0x01)
        #expect(VideoKind.movie.rawValue == 0x02)
        #expect(VideoKind.musicVideo.rawValue == 0x20)
        #expect(VideoKind.tvShow.rawValue == 0x40)

        #expect(VideoFilter.allCases.count == 4)
        #expect(VideoFilter.all.rawValue == "all")
        #expect(VideoFilter.movies.rawValue == "movies")
        #expect(VideoFilter.tvShows.rawValue == "tvShows")
        #expect(VideoFilter.musicVideos.rawValue == "musicVideos")

        #expect(LibraryTab.videos.rawValue == "videos")
        #expect(LibraryTab.videos.iconName == "film.stack")
    }

    @Test("SubtitleService parses SRT format, timestamps and strips HTML")
    func testSubtitleParsing() {
        let sampleSRT = """
        1
        00:00:01,500 --> 00:00:04,000
        <i>Olá mundo!</i> Bem-vindo ao <b>iPod</b>.

        2
        00:01:30.250 --> 00:01:35.000
        Segunda linha de diálogo
        com quebra de linha.
        """

        let cues = SubtitleService.parseSRTString(sampleSRT)
        #expect(cues.count == 2)

        #expect(cues[0].id == 1)
        #expect(cues[0].startTime == 1.5)
        #expect(cues[0].endTime == 4.0)
        #expect(cues[0].text == "Olá mundo! Bem-vindo ao iPod.")

        #expect(cues[1].id == 2)
        #expect(cues[1].startTime == 90.25)
        #expect(cues[1].endTime == 95.0)
        #expect(cues[1].text.contains("Segunda linha"))
    }

    @Test("ChapterService generates automatic chapters and FFMETADATA")
    func testChapterGeneration() {
        // 25 minutes (1500 seconds), interval of 10 min -> 3 chapters
        let chapters = ChapterService.generateAutomaticChapters(totalDuration: 1500, intervalMinutes: 10)
        #expect(chapters.count == 3)
        #expect(chapters[0].startTime == 0.0)
        #expect(chapters[0].endTime == 600.0)
        #expect(chapters[0].title == "Capítulo 1")

        #expect(chapters[1].startTime == 600.0)
        #expect(chapters[1].endTime == 1200.0)
        #expect(chapters[1].title == "Capítulo 2")

        #expect(chapters[2].startTime == 1200.0)
        #expect(chapters[2].endTime == 1500.0)
        #expect(chapters[2].title == "Capítulo 3")

        // FFMETADATA generation
        let ffmeta = ChapterService.generateFFMetadata(chapters: chapters, title: "Test Film")
        #expect(ffmeta.contains(";FFMETADATA1"))
        #expect(ffmeta.contains("[CHAPTER]"))
        #expect(ffmeta.contains("START=0"))
        #expect(ffmeta.contains("END=600000"))

        // Parse from text
        let textChapters = """
        00:00:00 Intro
        00:05:00 The Confrontation
        00:15:30 Epilogue
        """
        let parsed = ChapterService.parseChaptersFromText(textChapters, totalDuration: 1200)
        #expect(parsed.count == 3)
        #expect(parsed[0].title == "Intro")
        #expect(parsed[1].startTime == 300.0)
        #expect(parsed[2].startTime == 930.0)
        #expect(parsed[2].endTime == 1200.0)
    }

    @Test("VideoPresetMode and Pan & Scan dimensions")
    func testPresetsAndPanScan() {
        let dummyDevice = iPodDevice(
            name: "Classic",
            mountPath: URL(fileURLWithPath: "/tmp/mock"),
            modelName: "iPod Classic"
        )

        let autoTarget = VideoConversionTarget.target(for: dummyDevice, preset: .auto)
        #expect(autoTarget.maxWidth == 640)
        #expect(autoTarget.maxHeight == 480)

        let nanoTarget = VideoConversionTarget.target(for: dummyDevice, preset: .nano320x240)
        #expect(nanoTarget.maxWidth == 320)
        #expect(nanoTarget.maxHeight == 240)

        let panScanDim = VideoConverterService.calculatePanAndScanDimensions(
            sourceWidth: 1920,
            sourceHeight: 1080,
            maxWidth: 640,
            maxHeight: 480
        )
        #expect(panScanDim.width == 640)
        #expect(panScanDim.height == 480)
    }

    @Test("Verify rememberPlaybackPosition and skipWhenShuffling serialization")
    func testPlaybackFlagsRoundtrip() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let videoTrack = iPodTrack(
            id: 501,
            title: "Podcast Video",
            durationMs: 3600000,
            ipodPath: ":iPod_Control:Music:F00:PODV.m4v",
            fileFormat: "m4v",
            movieFlag: 1,
            mediaType: 0x02,
            rememberPlaybackPosition: true,
            skipWhenShuffling: true,
            volumeAdjustment: -120
        )

        let normalSong = iPodTrack(
            id: 502,
            title: "Fast Song",
            durationMs: 180000,
            ipodPath: ":iPod_Control:Music:F00:SONG.mp3",
            fileFormat: "mp3",
            rememberPlaybackPosition: false,
            skipWhenShuffling: false,
            volumeAdjustment: 85
        )

        let lib = iPodLibrary(
            tracks: [videoTrack, normalSong],
            playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [501, 502])]
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        let parser = iTunesDBParser()
        let parsedLib = try parser.parse(data: data)

        let parsedVid = try #require(parsedLib.tracks.first { $0.id == 501 })
        #expect(parsedVid.rememberPlaybackPosition == true)
        #expect(parsedVid.skipWhenShuffling == true)
        #expect(parsedVid.volumeAdjustment == -120)

        let parsedSong = try #require(parsedLib.tracks.first { $0.id == 502 })
        #expect(parsedSong.rememberPlaybackPosition == false)
        #expect(parsedSong.skipWhenShuffling == false)
        #expect(parsedSong.volumeAdjustment == 85)
    }

    @Test("Verify VideoConversionTelemetry and VideoBatchTelemetry calculations")
    func testTelemetryCalculations() {
        let telemetry = VideoConversionTelemetry(
            progress: 0.5,
            fps: 420.0,
            speed: 14.0,
            currentSeconds: 3600.0,
            totalSeconds: 7200.0,
            remainingSeconds: 257.14,
            hardwareAccelerated: true
        )

        #expect(telemetry.progress == 0.5)
        #expect(telemetry.fps == 420.0)
        #expect(telemetry.speed == 14.0)
        #expect(telemetry.currentSeconds == 3600.0)
        #expect(telemetry.totalSeconds == 7200.0)
        #expect(telemetry.hardwareAccelerated == true)

        let batch = TrackImporter.VideoBatchTelemetry(
            currentItemIndex: 0,
            totalItemsCount: 2,
            currentItemTitle: "Episode 1",
            currentItemProgress: 0.5,
            overallProgress: 0.25,
            conversionTelemetry: telemetry,
            statusText: "Transcodificando..."
        )

        #expect(batch.currentItemIndex == 0)
        #expect(batch.totalItemsCount == 2)
        #expect(batch.currentItemTitle == "Episode 1")
        #expect(batch.overallProgress == 0.25)
        #expect(batch.conversionTelemetry?.speed == 14.0)
    }
}
