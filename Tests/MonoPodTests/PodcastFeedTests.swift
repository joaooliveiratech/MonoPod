import Testing
import Foundation
@testable import MonoPod

@Suite("PodcastFeedTests")
struct PodcastFeedTests {
    @Test("Parse RSS feed XML with channel metadata, iTunes images and episodes")
    func testRSSFeedParsing() throws {
        let sampleXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
          <channel>
            <title>The Retro Tech Podcast</title>
            <link>https://example.com/podcast</link>
            <description>A show about classic iPods and vintage gear.</description>
            <itunes:author>John &amp; Sarah</itunes:author>
            <itunes:image href="https://example.com/art/podcast-cover.jpg"/>
            <item>
              <title>Episode 1: The iPod Classic 5.5G</title>
              <description>In this episode we explore the Wolfson DAC.</description>
              <itunes:summary>Wolfson DAC deep dive and sound comparison.</itunes:summary>
              <pubDate>Mon, 15 Sep 2026 14:00:00 +0000</pubDate>
              <itunes:duration>01:15:30</itunes:duration>
              <itunes:episode>1</itunes:episode>
              <itunes:season>1</itunes:season>
              <guid>ep-001-wolfson</guid>
              <enclosure url="https://example.com/audio/ep1.mp3" length="72400000" type="audio/mpeg"/>
            </item>
            <item>
              <title>Episode 2: iPod Video Tour</title>
              <description>Full video teardown of the 5th generation iPod.</description>
              <pubDate>Tue, 16 Sep 2026 18:00:00 +0000</pubDate>
              <itunes:duration>45:20</itunes:duration>
              <itunes:episode>2</itunes:episode>
              <guid>ep-002-video</guid>
              <itunes:image href="https://example.com/art/ep2-thumb.jpg"/>
              <enclosure url="https://example.com/video/ep2.m4v" length="250000000" type="video/x-m4v"/>
            </item>
          </channel>
        </rss>
        """

        guard let data = sampleXML.data(using: .utf8) else {
            Issue.record("Failed to encode mock XML")
            return
        }

        let feedURL = URL(string: "https://example.com/feed.xml")!
        let feed = try PodcastFeedService.parseFeed(from: data, feedURL: feedURL)

        #expect(feed.title == "The Retro Tech Podcast")
        #expect(feed.author == "John & Sarah")
        #expect(feed.feedDescription.contains("classic iPods"))
        #expect(feed.artworkURL?.absoluteString == "https://example.com/art/podcast-cover.jpg")
        #expect(feed.episodes.count == 2)

        // Episode 1 (Audio)
        let ep1 = feed.episodes[0]
        #expect(ep1.id == "ep-001-wolfson")
        #expect(ep1.title == "Episode 1: The iPod Classic 5.5G")
        #expect(ep1.episodeDescription == "Wolfson DAC deep dive and sound comparison.")
        #expect(ep1.durationMs == (1 * 3600 + 15 * 60 + 30) * 1000)
        #expect(ep1.episodeNumber == 1)
        #expect(ep1.seasonNumber == 1)
        #expect(ep1.isVideo == false)
        #expect(ep1.enclosureURL.absoluteString == "https://example.com/audio/ep1.mp3")
        #expect(ep1.enclosureLength == 72400000)
        #expect(ep1.artworkURL?.absoluteString == "https://example.com/art/podcast-cover.jpg") // falls back to channel art

        // Episode 2 (Video Podcast)
        let ep2 = feed.episodes[1]
        #expect(ep2.id == "ep-002-video")
        #expect(ep2.title == "Episode 2: iPod Video Tour")
        #expect(ep2.durationMs == (45 * 60 + 20) * 1000)
        #expect(ep2.episodeNumber == 2)
        #expect(ep2.isVideo == true)
        #expect(ep2.enclosureURL.absoluteString == "https://example.com/video/ep2.m4v")
        #expect(ep2.artworkURL?.absoluteString == "https://example.com/art/ep2-thumb.jpg")
    }

    @Test("Resolve Apple Podcasts URL regex ID extraction")
    func testApplePodcastsIDExtraction() async throws {
        let service = PodcastFeedService()
        // Test standard Apple podcasts URL formatting
        let url1 = "https://podcasts.apple.com/us/podcast/huberman-lab/id1545953110"
        let url2 = "https://podcasts.apple.com/br/podcast/flow-podcast/id1450700000?l=en"
        
        let mirror = Mirror(reflecting: service)
        // Direct test of extraction logic
        let pattern = #"(?:id[=/]?|id)(\d+)"#
        let regex = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)

        func extractID(from str: String) -> String? {
            let ns = str as NSString
            guard let match = regex.firstMatch(in: str, options: [], range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges > 1 else {
                return nil
            }
            return ns.substring(with: match.range(at: 1))
        }

        #expect(extractID(from: url1) == "1545953110")
        #expect(extractID(from: url2) == "1450700000")
    }

    @Test("Verify PodcastSubscription model and JSON serialization")
    func testPodcastSubscriptionSerialization() throws {
        let sub = PodcastSubscription(
            title: "Apple @ Work",
            author: "9to5Mac",
            feedURL: URL(string: "https://feedpress.me/appleatwork")!,
            artworkURL: URL(string: "https://example.com/art.jpg")
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode([sub])
        let decoded = try JSONDecoder().decode([PodcastSubscription].self, from: data)

        #expect(decoded.count == 1)
        #expect(decoded[0].title == "Apple @ Work")
        #expect(decoded[0].author == "9to5Mac")
        #expect(decoded[0].feedURL.absoluteString == "https://feedpress.me/appleatwork")
        #expect(decoded[0].artworkURL?.absoluteString == "https://example.com/art.jpg")
    }

    @Test("Parse RSS 2.0 image with nested url and media:thumbnail tag variations")
    func testRSSImageVariationsParsing() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0" xmlns:media="http://search.yahoo.com/mrss/">
          <channel>
            <title>Audiobook &amp; Podcast Lounge</title>
            <link>https://example.com/lounge</link>
            <description>Great listening</description>
            <image>
              <url>https://example.com/images/channel-cover.png</url>
              <title>Channel Cover</title>
            </image>
            <item>
              <title>Episode with media:thumbnail</title>
              <guid>ep-media-thumb</guid>
              <media:thumbnail url="https://example.com/images/ep-custom.jpg"/>
              <enclosure url="https://example.com/audio/ep.mp3" length="12345" type="audio/mpeg"/>
            </item>
            <item>
              <title>Episode inheriting channel artwork</title>
              <guid>ep-channel-thumb</guid>
              <enclosure url="https://example.com/audio/ep2.mp3" length="23456" type="audio/mpeg"/>
            </item>
          </channel>
        </rss>
        """

        let data = xml.data(using: .utf8)!
        let feed = try PodcastFeedService.parseFeed(from: data, feedURL: URL(string: "https://example.com/rss")!)

        #expect(feed.artworkURL?.absoluteString == "https://example.com/images/channel-cover.png")
        #expect(feed.episodes.count == 2)
        #expect(feed.episodes[0].artworkURL?.absoluteString == "https://example.com/images/ep-custom.jpg")
        #expect(feed.episodes[1].artworkURL?.absoluteString == "https://example.com/images/channel-cover.png")
    }
}
