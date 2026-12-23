import Testing
import Foundation
@testable import MonoPod

@Suite("iTunesDBSerializationTests")
struct iTunesDBSerializationTests {
    @Test("Roundtrip serialization and parsing of iTunesDB")
    func testSerializationRoundtrip() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let track1 = iPodTrack(
            id: 1,
            title: "One More Time",
            artist: "Daft Punk",
            album: "Discovery",
            genre: "Electronic",
            year: 2001,
            trackNumber: 1,
            totalTracks: 14,
            bitrate: 320,
            sampleRate: 44100,
            durationMs: 320000,
            fileSize: 12000000,
            ipodPath: ":iPod_Control:Music:F00:ABCD.mp3",
            fileFormat: "mp3"
        )

        let track2 = iPodTrack(
            id: 2,
            title: "Aerodynamic",
            artist: "Daft Punk",
            album: "Discovery",
            genre: "Electronic",
            year: 2001,
            trackNumber: 2,
            totalTracks: 14,
            bitrate: 320,
            sampleRate: 44100,
            durationMs: 212000,
            fileSize: 8500000,
            ipodPath: ":iPod_Control:Music:F01:EFGH.mp3",
            fileFormat: "mp3"
        )

        let masterPlaylist = iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [1, 2])
        let customPlaylist = iPodPlaylist(name: "Favorites", isMaster: false, trackIDs: [1])

        let originalLib = iPodLibrary(
            tracks: [track1, track2],
            playlists: [masterPlaylist, customPlaylist],
            dbID: 0x1234567890ABCDEF,
            version: 0x30,
            hashingScheme: 1
        )

        let writer = iTunesDBWriter()
        let binaryData = try writer.write(library: originalLib, firewireID: fwID)

        #expect(binaryData.count > 0)
        #expect(binaryData.prefix(4) == Data("mhbd".utf8))

        let parser = iTunesDBParser()
        let parsedLib = try parser.parse(data: binaryData)

        #expect(parsedLib.tracks.count == 2)
        #expect(parsedLib.tracks[0].title == "One More Time")
        #expect(parsedLib.tracks[0].artist == "Daft Punk")
        #expect(parsedLib.tracks[0].album == "Discovery")
        #expect(parsedLib.tracks[0].trackNumber == 1)
        #expect(parsedLib.tracks[0].durationMs == 320000)

        #expect(parsedLib.tracks[1].title == "Aerodynamic")
        #expect(parsedLib.tracks[1].artist == "Daft Punk")

        #expect(parsedLib.playlists.count == 2)
        #expect(parsedLib.playlists[0].isMaster == true)
        #expect(parsedLib.playlists[0].trackIDs == [1, 2])
        #expect(parsedLib.playlists[1].name == "Favorites")
        #expect(parsedLib.playlists[1].trackIDs == [1])
    }

    @Test("Verify full 8 datasets layout required by iPod Classic firmware")
    func testDatasetsStructure() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let track1 = iPodTrack(
            id: 1,
            title: "Strobe",
            artist: "Deadmau5",
            album: "For Lack of a Better Name",
            genre: "Electronic",
            year: 2009,
            trackNumber: 1,
            fileSize: 20000000,
            ipodPath: ":iPod_Control:Music:F02:STRB.mp3",
            fileFormat: "mp3"
        )

        let originalLib = iPodLibrary(
            tracks: [track1],
            playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [1])],
            dbID: 0x9988776655443322,
            version: 0x30,
            hashingScheme: 1
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: originalLib, firewireID: fwID)

        let reader = BinaryReader(data: data)
        let magic = try reader.readFourCC()
        #expect(magic == "mhbd")

        let headerLen = Int(try reader.readUInt32())
        #expect(headerLen == 244)

        _ = try reader.readUInt32() // totalLength
        _ = try reader.readUInt32() // compressed

        let version = try reader.readUInt32()
        #expect(version == 0x30)

        let childCount = try reader.readUInt32()
        #expect(childCount == 8) // All 8 standard datasets!

        // Read all datasets sequentially
        reader.seek(to: headerLen)
        var datasetTypes: [UInt32] = []

        for _ in 0..<Int(childCount) {
            let offset = reader.offset
            let chunkMagic = try reader.readFourCC()
            #expect(chunkMagic == "mhsd")

            let chunkHeaderLen = Int(try reader.readUInt32())
            let chunkTotalLen = Int(try reader.readUInt32())
            let datasetType = try reader.readUInt32()
            datasetTypes.append(datasetType)

            // Inspect specific datasets
            if datasetType == 4 {
                // Dataset 4: Albums (MHLA)
                reader.seek(to: offset + chunkHeaderLen)
                let mhlaTag = try reader.readFourCC()
                #expect(mhlaTag == "mhla")
                _ = try reader.readUInt32() // mhla header len
                let albumCount = try reader.readUInt32()
                #expect(albumCount == 1)
            } else if datasetType == 8 {
                // Dataset 8: Artists (MHLI)
                reader.seek(to: offset + chunkHeaderLen)
                let mhliTag = try reader.readFourCC()
                #expect(mhliTag == "mhli")
                _ = try reader.readUInt32() // mhli header len
                let artistCount = try reader.readUInt32()
                #expect(artistCount == 1)
            }

            reader.seek(to: offset + chunkTotalLen)
        }

        #expect(datasetTypes == [1, 3, 2, 4, 8, 6, 10, 5])

        // Verify Hash58 at 0x58
        let hashAt0x58 = data.subdata(in: 0x58..<0x6C)
        #expect(hashAt0x58.count == 20)
        #expect(hashAt0x58 != Data(repeating: 0, count: 20))
    }

    @Test("Verify MHIT contains album_id at 0x120 and id0x24 at 0x124")
    func testAlbumAndArtistLinkage() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let track = iPodTrack(
            id: 42,
            title: "Test Track",
            artist: "Test Artist",
            album: "Test Album",
            fileSize: 1000,
            ipodPath: ":iPod_Control:Music:F00:TEST.mp3",
            fileFormat: "mp3"
        )

        var ref = ITunesDBReferenceInfo()
        ref.id0x24 = 0xAABBCCDDEEFF0011

        let lib = iPodLibrary(
            tracks: [track],
            playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [42])],
            referenceInfo: ref
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        let reader = BinaryReader(data: data)
        // Skip MHBD (244) and MHSD 1 (96) and MHLT (92)
        reader.seek(to: 244 + 96 + 92)

        let mhitOffset = reader.offset
        let mhitMagic = try reader.readFourCC()
        #expect(mhitMagic == "mhit")

        let mhitHeaderLen = try reader.readUInt32()
        #expect(mhitHeaderLen == 584)

        reader.seek(to: mhitOffset + 0x120)
        let albumID = try reader.readUInt32()
        #expect(albumID == 1) // First album assigned ID 1

        let id0x24 = try reader.readUInt64()
        #expect(id0x24 == 0xAABBCCDDEEFF0011)

        let fileSize = try reader.readUInt32()
        #expect(fileSize == 1000)

        // Verify artist ID at 0x1E0
        reader.seek(to: mhitOffset + 0x1E0)
        let artistID = try reader.readUInt32()
        #expect(artistID == 1)
    }

    @Test("Verify MHIP contains child MHOD 100 with position")
    func testMHIPChildMHOD100() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let track1 = iPodTrack(id: 10, title: "T1", ipodPath: ":iPod_Control:Music:F00:A.mp3")
        let track2 = iPodTrack(id: 20, title: "T2", ipodPath: ":iPod_Control:Music:F00:B.mp3")

        let pl = iPodPlaylist(name: "TestPL", isMaster: true, trackIDs: [10, 20])
        let lib = iPodLibrary(tracks: [track1, track2], playlists: [pl])

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        // Find MHSD 2
        let reader = BinaryReader(data: data)
        reader.seek(to: 244) // after MHBD

        var foundMHSD2 = false
        while reader.remainingBytes >= 96 {
            let offset = reader.offset
            guard let tag = try? reader.readFourCC(), tag == "mhsd" else { break }
            let headerLen = Int(try reader.readUInt32())
            let totalLen = Int(try reader.readUInt32())
            let dsType = try reader.readUInt32()

            if dsType == 2 {
                foundMHSD2 = true
                reader.seek(to: offset + headerLen) // MHLP start
                let mhlpTag = try reader.readFourCC()
                #expect(mhlpTag == "mhlp")
                reader.seek(to: offset + headerLen + 92) // MHYP start
                let mhypTag = try reader.readFourCC()
                #expect(mhypTag == "mhyp")
                let mhypHeaderLen = Int(try reader.readUInt32())
                #expect(mhypHeaderLen == 108)

                // Seek after MHYP header and Title MHOD
                reader.seek(to: offset + headerLen + 92 + mhypHeaderLen)
                let titleMhodTag = try reader.readFourCC()
                #expect(titleMhodTag == "mhod")
                _ = try reader.readUInt32() // 24
                let titleMhodTotal = Int(try reader.readUInt32())

                // Next should be first MHIP
                reader.seek(to: offset + headerLen + 92 + mhypHeaderLen + titleMhodTotal)
                let mhipTag = try reader.readFourCC()
                #expect(mhipTag == "mhip")
                let mhipHeaderLen = Int(try reader.readUInt32())
                #expect(mhipHeaderLen == 76)
                let mhipTotalLen = Int(try reader.readUInt32())
                #expect(mhipTotalLen == 120) // 76 + 44
                let childCount = try reader.readUInt32()
                #expect(childCount == 1)

                // Read child MHOD 100
                reader.seek(to: offset + headerLen + 92 + mhypHeaderLen + titleMhodTotal + mhipHeaderLen)
                let mhod100Tag = try reader.readFourCC()
                #expect(mhod100Tag == "mhod")
                let mhod100Header = try reader.readUInt32()
                #expect(mhod100Header == 24)
                let mhod100Total = try reader.readUInt32()
                #expect(mhod100Total == 44)
                let mhodType = try reader.readUInt32()
                #expect(mhodType == 100)

                // Position at offset 0x18 from mhod start
                reader.seek(to: offset + headerLen + 92 + mhypHeaderLen + titleMhodTotal + mhipHeaderLen + 0x18)
                let position = try reader.readUInt32()
                #expect(position == 1) // First track has position 1
                break
            }

            reader.seek(to: offset + totalLen)
        }

        #expect(foundMHSD2 == true)
    }

    @Test("Verify string MHOD UTF-16LE encoding type 1 and flag 1")
    func testStringMHODEncoding() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])
        let track = iPodTrack(id: 1, title: "HelloWorld", ipodPath: ":iPod_Control:Music:F00:HW.mp3")
        let lib = iPodLibrary(tracks: [track], playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [1])])

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        let reader = BinaryReader(data: data)
        // Skip MHBD (244) + MHSD 1 (96) + MHLT (92) + MHIT header (584)
        reader.seek(to: 244 + 96 + 92 + 584)

        let mhodTag = try reader.readFourCC()
        #expect(mhodTag == "mhod")
        let headerLen = try reader.readUInt32()
        #expect(headerLen == 24)
        _ = try reader.readUInt32() // total length
        let mhodType = try reader.readUInt32()
        #expect(mhodType == 1) // Title
        reader.seek(to: 244 + 96 + 92 + 584 + 0x18)
        let stringType = try reader.readUInt32()
        #expect(stringType == 1) // 1 = UTF-16LE
        let strLen = try reader.readUInt32()
        #expect(strLen > 0)
        let unknownFlag = try reader.readUInt32()
        #expect(unknownFlag == 1) // Must be 1
    }

    @Test("Verify MHIT header firmware flags: mediatype, checked, mark_unplayed, dbid2, codec flags")
    func testMHITFirmwareFlags() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])
        let mp3Track = iPodTrack(
            id: 42,
            title: "Test MP3",
            ipodPath: ":iPod_Control:Music:F00:TEST.mp3",
            fileFormat: "mp3",
            hasLyrics: true
        )
        let aacTrack = iPodTrack(
            id: 43,
            title: "Test AAC",
            ipodPath: ":iPod_Control:Music:F00:TEST.m4a",
            fileFormat: "m4a"
        )
        let lib = iPodLibrary(
            tracks: [mp3Track, aacTrack],
            playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [42, 43])]
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        let reader = BinaryReader(data: data)

        // Verify MHBD tzoffset at 0x6C
        reader.seek(to: 0x6C)
        let tzOffset = try reader.readInt32()
        #expect(tzOffset == Int32(TimeZone.current.secondsFromGMT()))

        // MHIT 1 (MP3) starts at 244 + 96 + 92 = 432
        let mhit1Offset = 244 + 96 + 92
        reader.seek(to: mhit1Offset)
        #expect(try reader.readFourCC() == "mhit")
        let mhitHeaderLen = try reader.readUInt32()
        #expect(mhitHeaderLen == 584)
        let mhit1TotalLen = Int(try reader.readUInt32())

        // trackID at 0x10
        reader.seek(to: mhit1Offset + 0x10)
        #expect(try reader.readUInt32() == 42)

        // visible at 0x14
        reader.seek(to: mhit1Offset + 0x14)
        #expect(try reader.readUInt32() == 1)

        // FourCC at 0x18
        reader.seek(to: mhit1Offset + 0x18)
        #expect(try reader.readFourCC() == "mp3 ")

        // type2 at 0x1D
        reader.seek(to: mhit1Offset + 0x1D)
        #expect(try reader.readUInt8() == 1) // MP3 type2 = 1

        // dbid at 0x70
        reader.seek(to: mhit1Offset + 0x70)
        let dbid = try reader.readUInt64()
        #expect(dbid == 42)

        // checked at 0x78
        reader.seek(to: mhit1Offset + 0x78)
        #expect(try reader.readUInt8() == 1) // Must be 1 (checked)

        // unk144 at 0x90
        reader.seek(to: mhit1Offset + 0x90)
        #expect(try reader.readUInt16() == 0x000C) // MP3 unk144 = 0x000C

        // dbid2 at 0xA8
        reader.seek(to: mhit1Offset + 0xA8)
        #expect(try reader.readUInt64() == 42) // Must match dbid

        // lyrics_flag at 0xB0 (offset 176)
        reader.seek(to: mhit1Offset + 0xB0)
        #expect(try reader.readUInt8() == 1) // lyrics_flag = 1 for mp3Track

        // mark_unplayed at 0xB2
        reader.seek(to: mhit1Offset + 0xB2)
        #expect(try reader.readUInt8() == 1) // Must be 1

        // mediatype at 0xD0
        reader.seek(to: mhit1Offset + 0xD0)
        let mediatype = try reader.readUInt32()
        #expect(mediatype == 1) // ITDB_MEDIATYPE_AUDIO = 1 for iPod menus!

        // MHIT 2 (AAC) starts after MHIT 1 total length
        let mhit2Offset = mhit1Offset + mhit1TotalLen
        reader.seek(to: mhit2Offset)
        #expect(try reader.readFourCC() == "mhit")

        // trackID at 0x10
        reader.seek(to: mhit2Offset + 0x10)
        #expect(try reader.readUInt32() == 43)

        // FourCC at 0x18
        reader.seek(to: mhit2Offset + 0x18)
        #expect(try reader.readFourCC() == "mp4 ")

        // type2 at 0x1D
        reader.seek(to: mhit2Offset + 0x1D)
        #expect(try reader.readUInt8() == 0) // AAC type2 = 0

        // unk144 at 0x90
        reader.seek(to: mhit2Offset + 0x90)
        #expect(try reader.readUInt16() == 0x0033) // AAC unk144 = 0x0033

        // lyrics_flag at 0xB0 (offset 176)
        reader.seek(to: mhit2Offset + 0xB0)
        #expect(try reader.readUInt8() == 0) // lyrics_flag = 0 for aacTrack

        // mediatype at 0xD0
        reader.seek(to: mhit2Offset + 0xD0)
        #expect(try reader.readUInt32() == 1) // ITDB_MEDIATYPE_AUDIO = 1
    }

    @Test("Verify iTunesDBParser preserves hasLyrics flag")
    func testLyricsFlagRoundtrip() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])
        let trackWithLyrics = iPodTrack(
            id: 100,
            title: "Song With Lyrics",
            ipodPath: ":iPod_Control:Music:F00:LYR1.mp3",
            fileFormat: "mp3",
            hasLyrics: true
        )
        let trackWithoutLyrics = iPodTrack(
            id: 101,
            title: "Song Without Lyrics",
            ipodPath: ":iPod_Control:Music:F00:LYR2.mp3",
            fileFormat: "mp3",
            hasLyrics: false
        )
        let lib = iPodLibrary(
            tracks: [trackWithLyrics, trackWithoutLyrics],
            playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [100, 101])]
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        let parser = iTunesDBParser()
        let parsedLib = try parser.parse(data: data)

        #expect(parsedLib.tracks.count == 2)
        let t1 = parsedLib.tracks.first(where: { $0.id == 100 })
        let t2 = parsedLib.tracks.first(where: { $0.id == 101 })

        #expect(t1?.hasLyrics == true)
        #expect(t2?.hasLyrics == false)
    }

    @Test("Verify video playlist serialization and parsing")
    func testVideoPlaylistSerialization() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])
        let videoTrack = iPodTrack(
            id: 200,
            title: "Short Film",
            ipodPath: ":iPod_Control:Music:F00:FILM.m4v",
            fileFormat: "m4v",
            movieFlag: 1,
            mediaType: 0x02
        )
        let masterPl = iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [200])
        let videoPl = iPodPlaylist(id: 42, name: "Favorite Shorts", isMaster: false, trackIDs: [200], isVideo: true)

        let lib = iPodLibrary(
            tracks: [videoTrack],
            playlists: [masterPl, videoPl]
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        let parser = iTunesDBParser()
        let parsedLib = try parser.parse(data: data)

        let parsedVideoPl = parsedLib.playlists.first { $0.name == "Favorite Shorts" }
        #expect(parsedVideoPl != nil)
        #expect(parsedVideoPl?.isVideo == true)
        #expect(parsedVideoPl?.trackIDs == [200])
    }

    @Test("Verify podcast firmware flags, mark_unplayed, URLs, and podcast playlist serialization")
    func testPodcastFirmwareFlagsSerialization() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let audioPodcast = iPodTrack(
            id: 301,
            title: "Audio Episode 1",
            artist: "Podcaster A",
            album: "Daily Tech Show",
            genre: "Podcast",
            mediaType: 0x04,
            isUnplayed: true,
            podcastEnclosureURL: "https://cdn.example.com/audio1.mp3",
            podcastRSSURL: "https://example.com/feed.xml"
        )

        let videoPodcast = iPodTrack(
            id: 302,
            title: "Video Episode 2",
            artist: "Podcaster B",
            album: "Video Cast",
            genre: "Podcast",
            mediaType: 0x06,
            isUnplayed: false,
            podcastEnclosureURL: "https://cdn.example.com/video2.m4v",
            podcastRSSURL: "https://example.com/videofeed.xml"
        )

        let regularSong = iPodTrack(
            id: 303,
            title: "Regular Song",
            artist: "Band X",
            album: "Album Y",
            mediaType: 0x01,
            isUnplayed: false
        )

        let lib = iPodLibrary(
            tracks: [audioPodcast, videoPodcast, regularSong],
            playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [301, 302, 303])]
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        // Find MHIT for audioPodcast (id: 301) and videoPodcast (id: 302)
        let parser = iTunesDBParser()
        let parsedLib = try parser.parse(data: data)

        #expect(parsedLib.tracks.count == 3)
        let parsedAudio = parsedLib.tracks.first { $0.id == 301 }
        let parsedVideo = parsedLib.tracks.first { $0.id == 302 }
        let parsedMusic = parsedLib.tracks.first { $0.id == 303 }

        #expect(parsedAudio != nil)
        #expect(parsedAudio?.isPodcast == true)
        #expect(parsedAudio?.isAudioPodcast == true)
        #expect(parsedAudio?.isVideoPodcast == false)
        #expect(parsedAudio?.mediaType == 0x04)
        #expect(parsedAudio?.rememberPlaybackPosition == true)
        #expect(parsedAudio?.skipWhenShuffling == true)
        #expect(parsedAudio?.isUnplayed == true)
        #expect(parsedAudio?.podcastEnclosureURL == "https://cdn.example.com/audio1.mp3")
        #expect(parsedAudio?.podcastRSSURL == "https://example.com/feed.xml")

        #expect(parsedVideo != nil)
        #expect(parsedVideo?.isPodcast == true)
        #expect(parsedVideo?.isVideoPodcast == true)
        #expect(parsedVideo?.mediaType == 0x06)
        #expect(parsedVideo?.rememberPlaybackPosition == true)
        #expect(parsedVideo?.skipWhenShuffling == true)
        #expect(parsedVideo?.isUnplayed == false)
        #expect(parsedVideo?.podcastEnclosureURL == "https://cdn.example.com/video2.m4v")
        #expect(parsedVideo?.podcastRSSURL == "https://example.com/videofeed.xml")

        #expect(parsedMusic != nil)
        #expect(parsedMusic?.isPodcast == false)
        #expect(parsedMusic?.mediaType == 0x01)

        // Verify Podcasts playlist was generated
        let podcastPl = parsedLib.playlists.first { $0.isPodcast }
        #expect(podcastPl != nil)
        #expect(podcastPl?.isPodcast == true)
        #expect(podcastPl?.trackIDs.contains(301) == true)
        #expect(podcastPl?.trackIDs.contains(302) == true)
        #expect(podcastPl?.trackIDs.contains(303) == false)

        // Verify Master playlist contains all tracks including podcasts
        let masterPl = parsedLib.playlists.first { $0.isMaster }
        #expect(masterPl != nil)
        #expect(masterPl?.trackIDs.contains(301) == true)
        #expect(masterPl?.trackIDs.contains(302) == true)
        #expect(masterPl?.trackIDs.contains(303) == true)
    }

    @Test("iTunesDBWriter refuses unsigned write when requireSignature is true and clears hashingScheme when unsigned")
    func testRequireSignatureEnforcement() throws {
        let track = iPodTrack(id: 1, title: "Test", ipodPath: ":iPod_Control:Music:F00:TEST.m4a")
        let lib = iPodLibrary(tracks: [track], playlists: [], hashingScheme: 1)
        let writer = iTunesDBWriter()

        #expect(throws: iTunesDBWriteError.self) {
            _ = try writer.write(library: lib, firewireID: Data(), requireSignature: true)
        }

        let unsignedData = try writer.write(library: lib, firewireID: Data(), requireSignature: false)
        let unsignedReader = BinaryReader(data: unsignedData)
        unsignedReader.seek(to: 0x30)
        #expect(try unsignedReader.readUInt16() == 0)

        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x13, 0x82, 0x9B, 0x2F])
        let signedData = try writer.write(library: lib, firewireID: fwID, requireSignature: true)
        let signedReader = BinaryReader(data: signedData)
        signedReader.seek(to: 0x30)
        #expect(try signedReader.readUInt16() == 1)
        signedReader.seek(to: 0x58)
        let hashBytes = try signedReader.readBytes(20)
        #expect(hashBytes != Data(repeating: 0, count: 20))
    }
}
