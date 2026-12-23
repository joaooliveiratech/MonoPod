import Foundation
import Testing
@testable import MonoPod

@Suite("MediaAndUtilitiesTests")
struct MediaAndUtilitiesTests {

    @Test("HTMLTextCleaner strips tags, preserves paragraphs, and decodes named + numeric entities")
    func testHTMLTextCleaner() {
        let html = "<p>First &amp; foremost&#8212;clean text.</p><p>Second line<br/>with &#x266B; notes &nbsp; &ldquo;quoted&rdquo;.</p>"
        let cleaned = HTMLTextCleaner.clean(html)
        #expect(cleaned.contains("First & foremost—clean text."))
        #expect(cleaned.contains("Second line\nwith ♫ notes “quoted”."))
        #expect(!cleaned.contains("<p>"))
        #expect(!cleaned.contains("&amp;"))
    }

    @Test("HTMLTextCleaner decodes entities even when no HTML tags are present")
    func testHTMLTextCleanerPlainEntities() {
        let plain = "Rock &amp; Roll &#39;80s"
        #expect(HTMLTextCleaner.clean(plain) == "Rock & Roll '80s")
    }

    @Test("LyricsService parses synchronized LRC lines accurately")
    func testLRCParser() {
        let lrc = """
        [00:12.50] First line of song
        [01:05.250] Second line of song
        [00:05.00] Intro line
        """
        let lines = LyricsService.parseLRC(lrc)
        #expect(lines.count == 3)
        #expect(lines[0].text == "Intro line")
        #expect(lines[0].timestamp == 5.0)
        #expect(lines[1].text == "First line of song")
        #expect(abs(lines[1].timestamp - 12.5) < 0.001)
        #expect(lines[2].text == "Second line of song")
        #expect(abs(lines[2].timestamp - 65.25) < 0.001)
    }

    @Test("ArtworkSearchService normalizes Remastered, Deluxe, and featuring suffixes")
    func testTitleNormalization() {
        let service = ArtworkSearchService.shared
        #expect(service.normalizeTitle("Abbey Road (2019 Remastered)") == "Abbey Road")
        #expect(service.normalizeTitle("Random Access Memories [Deluxe Edition]") == "Random Access Memories")
        #expect(service.normalizeTitle("Get Lucky (feat. Pharrell Williams)") == "Get Lucky")
    }

    @Test("SubtitleService parses WebVTT, MM:SS timestamps, and ASS markup")
    func testSubtitleVTTAndMMSS() {
        #expect(SubtitleService.parseTimestamp("05:30") == 330.0)
        #expect(SubtitleService.parseTimestamp("01:02:03.500") == 3723.5)

        let vtt = """
        WEBVTT

        00:01.000 --> 00:04.500
        {\\an8}<i>Hello &amp; welcome</i>
        """
        let cues = SubtitleService.parseSRTString(vtt)
        #expect(cues.count == 1)
        #expect(cues[0].text == "Hello & welcome")
    }

    @Test("ChapterService escapes FFMETADATA1 special characters and parses MM:SS chapters")
    func testChapterEscapingAndMMSS() {
        let chapters = ChapterService.parseChaptersFromText("00:00 Intro = Part #1\n05:30 Main; Topic", totalDuration: 600)
        #expect(chapters.count == 2)
        #expect(chapters[1].startTime == 330.0)

        let ffmeta = ChapterService.generateFFMetadata(chapters: chapters, title: "Show #1 = Pilot")
        #expect(ffmeta.contains("title=Show \\#1 \\= Pilot"))
        #expect(ffmeta.contains("title=Intro \\= Part \\#1"))
        #expect(ffmeta.contains("title=Main\\; Topic"))
    }

    @Test("PodcastFeedService extracts Apple Podcasts ID without false slug matches")
    func testApplePodcastIDExtraction() {
        let service = PodcastFeedService.shared
        #expect(service.extractApplePodcastID(from: "https://podcasts.apple.com/us/podcast/android-123/id1450700000?l=en") == "1450700000")
        #expect(service.extractApplePodcastID(from: "https://podcasts.apple.com/br/podcast/flow-podcast/id1450700000") == "1450700000")
    }
}
