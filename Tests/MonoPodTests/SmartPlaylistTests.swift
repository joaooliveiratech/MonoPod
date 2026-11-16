import Testing
import Foundation
@testable import MonoPod

@Suite("SmartPlaylistTests")
struct SmartPlaylistTests {

    @Test("Verify Recently Added rule filters and sorts tracks by dateAdded")
    func testRecentlyAddedRule() {
        let now = Date()
        let t1 = iPodTrack(id: 1, title: "Old Song", dateAdded: now.addingTimeInterval(-40 * 24 * 3600))
        let t2 = iPodTrack(id: 2, title: "Recent Song A", dateAdded: now.addingTimeInterval(-10 * 24 * 3600))
        let t3 = iPodTrack(id: 3, title: "Recent Song B", dateAdded: now.addingTimeInterval(-2 * 24 * 3600))

        let def = SmartPlaylistDefinition.recentlyAdded(id: 10, days: 30, limit: 50)
        let matchedIDs = def.evaluate(against: [t1, t2, t3], referenceDate: now)

        #expect(matchedIDs == [3, 2])
    }

    @Test("Verify Most Played rule sorts descending by playCount and limits to Top 50")
    func testMostPlayedRule() {
        let t1 = iPodTrack(id: 1, title: "Unplayed", playCount: 0)
        let t2 = iPodTrack(id: 2, title: "Hit 1", playCount: 42)
        let t3 = iPodTrack(id: 3, title: "Hit 2", playCount: 105)
        let t4 = iPodTrack(id: 4, title: "Moderate", playCount: 15)

        let def = SmartPlaylistDefinition.mostPlayed(id: 11, limit: 2)
        let matchedIDs = def.evaluate(against: [t1, t2, t3, t4])

        #expect(matchedIDs == [3, 2])
    }

    @Test("Verify 5-Star Favorites rule filters tracks with rating 100")
    func testFiveStarsRule() {
        let t1 = iPodTrack(id: 1, title: "Zero Stars", rating: 0)
        let t2 = iPodTrack(id: 2, title: "Three Stars", rating: 60)
        let t3 = iPodTrack(id: 3, title: "Four Stars", rating: 80)
        let t4 = iPodTrack(id: 4, title: "Five Stars A", rating: 100)
        let t5 = iPodTrack(id: 5, title: "Five Stars B", rating: 100)

        let def = SmartPlaylistDefinition.fiveStars(id: 12)
        let matchedIDs = def.evaluate(against: [t1, t2, t3, t4, t5])

        #expect(matchedIDs.contains(4))
        #expect(matchedIDs.contains(5))
        #expect(!matchedIDs.contains(1))
        #expect(!matchedIDs.contains(2))
        #expect(!matchedIDs.contains(3))
    }

    @Test("Verify 80s and 90s Flashback rule filters tracks between 1980 and 1999")
    func testEightiesNinetiesRule() {
        let t1 = iPodTrack(id: 1, title: "70s Track", year: 1978)
        let t2 = iPodTrack(id: 2, title: "80s Track", year: 1984)
        let t3 = iPodTrack(id: 3, title: "90s Track", year: 1997)
        let t4 = iPodTrack(id: 4, title: "2000s Track", year: 2004)

        let def = SmartPlaylistDefinition.eightiesNineties(id: 13, startYear: 1980, endYear: 1999)
        let matchedIDs = def.evaluate(against: [t1, t2, t3, t4])

        #expect(matchedIDs == [2, 3])
    }

    @Test("Verify custom rule evaluation and media type isolation")
    func testCustomRuleEvaluation() {
        let t1 = iPodTrack(id: 1, title: "Rock Anthem", genre: "Classic Rock")
        let t2 = iPodTrack(id: 2, title: "Pop Song", genre: "Pop")
        let videoTrack = iPodTrack(id: 3, title: "Rock Video", genre: "Classic Rock", movieFlag: 1, mediaType: 0x02)
        let audiobookTrack = iPodTrack(id: 4, title: "Rock History", genre: "Classic Rock", bookmarkTimeMs: 12000)

        let rule = SmartRule(field: .genre, op: .contains, stringValue: "Rock")
        let def = SmartPlaylistDefinition(
            id: 14,
            preset: .custom,
            matchAllRules: true,
            rules: [rule],
            limit: 10,
            sortBy: .title
        )

        let matchedIDs = def.evaluate(against: [t1, t2, videoTrack, audiobookTrack])
        #expect(matchedIDs == [1])
    }

    @Test("Verify iTunesDBWriter and iTunesDBParser roundtrip for smart playlist flags and tracks")
    func testSmartPlaylistSerializationRoundtrip() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])

        let t1 = iPodTrack(id: 101, title: "Track One", artist: "Artist A", durationMs: 180000)
        let t2 = iPodTrack(id: 102, title: "Track Two", artist: "Artist B", durationMs: 200000)

        let smartPl = iPodPlaylist(
            id: 5,
            name: "Top 50 Most Played",
            isMaster: false,
            trackIDs: [102, 101],
            playlistDescription: "Top played on iPod",
            isSmart: true
        )

        let lib = iPodLibrary(
            tracks: [t1, t2],
            playlists: [iPodPlaylist(name: "iPod", isMaster: true, trackIDs: [101, 102]), smartPl]
        )

        let writer = iTunesDBWriter()
        let data = try writer.write(library: lib, firewireID: fwID)

        let parser = iTunesDBParser()
        let parsedLib = try parser.parse(data: data)

        let parsedSmart = try #require(parsedLib.playlists.first { $0.name == "Top 50 Most Played" })
        #expect(parsedSmart.isSmart == true)
        #expect(parsedSmart.name == "Top 50 Most Played")
        #expect(parsedSmart.trackIDs == [102, 101])
    }

    @Test("Verify SmartPlaylistService JSON persistence roundtrip")
    func testSmartPlaylistServicePersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = SmartPlaylistService()

        let def1 = SmartPlaylistDefinition.recentlyAdded(id: 201, days: 14, limit: 30)
        let def2 = SmartPlaylistDefinition.fiveStars(id: 202)

        service.saveDefinitions([def1, def2], to: tempDir)

        let loaded = service.loadDefinitions(from: tempDir)
        #expect(loaded.count == 2)
        #expect(loaded[201]?.preset == .recentlyAdded)
        #expect(loaded[202]?.preset == .fiveStars)
    }

    @Test("Verify AppState smart playlist creation and automatic recalculation")
    @MainActor
    func testAppStateSmartPlaylistCreation() {
        let appState = AppState()

        let now = Date()
        let t1 = iPodTrack(id: 1, title: "New Song", year: 1985, dateAdded: now, playCount: 50, rating: 100)
        let t2 = iPodTrack(id: 2, title: "Old Song", year: 2015, dateAdded: now.addingTimeInterval(-60 * 24 * 3600), playCount: 2, rating: 40)

        let lib = iPodLibrary(tracks: [t1, t2], playlists: [])
        let tempMount = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempMount, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempMount) }

        let dev = iPodDevice(name: "Test iPod", mountPath: tempMount, modelName: "iPod Classic", library: lib)
        appState.detector.selectedDevice = dev

        // Create Recently Added
        appState.createSmartPlaylist(preset: .recentlyAdded, name: "Recent Tunes", days: 30, limit: 50)
        #expect(appState.playlistsList.count == 1)
        let createdPl = appState.playlistsList[0]
        #expect(createdPl.isSmart == true)
        #expect(createdPl.name == "Recent Tunes")
        #expect(createdPl.trackIDs == [1])

        // Create 80s & 90s Flashback
        appState.createSmartPlaylist(preset: .eightiesNineties, name: "80s Flashback", startYear: 1980, endYear: 1989)
        #expect(appState.playlistsList.count == 2)
        let flashbackPl = appState.playlistsList.first { $0.name == "80s Flashback" }!
        #expect(flashbackPl.trackIDs == [1])
    }
}
