# MonoPod Podcasts Engine

MonoPod includes a complete, standalone Podcasts manager designed specifically for the Apple iPod. It allows you to subscribe to RSS feeds, discover shows via Apple Podcasts, download episodes directly to your iPod's internal storage, and synchronize unplayed states without requiring Apple Podcasts or iTunes.

---

## 1. Shows & Episodes Interface

MonoPod organizes podcasts into a clean two-level hierarchy matching the native iPod menu structure:

![MonoPod Podcasts Show & Episode Management](../img/podcasts.png)

### Key Interface Features

- **Show Header**: Displays high-resolution show artwork, creator / network details, total episode count, and unplayed episode count.
- **Filtering Tabs**: Quickly toggle between **All Episodes** and **Unplayed Episodes**.
- **Episode List**: Displays release dates, formatted durations (e.g., `56:54`), download file sizes (e.g., `52.2 MB`), and format badges (`MP3`, `M4A`).
- **Unplayed Indicators**: Blue status dots visually highlight unplayed episodes, matching the behavior of the iPod Click Wheel interface.
- **Batch Actions**: One-click actions to **Mark as Played**, **Mark as Unplayed**, or **Check for Episodes**.

---

## 2. Subscribing to Feeds

MonoPod offers two simple methods for adding new podcasts to your library:

### Method A: Direct RSS Feed URL

Click **+ Add Podcast** and paste any valid XML/RSS feed URL:
- Supports feeds from Libsyn, Transistor, Anchor, Megaphone, Substack, Simplecast, and self-hosted WordPress/custom feeds.
- Automatically parses episode enclosures, descriptions, publication dates, and embedded artwork.

### Method B: Apple Podcasts Directory Search

Search for shows by title, host, or paste an `https://podcasts.apple.com/...` web link:
- MonoPod resolves the Apple Podcasts Store ID using the iTunes Lookup API.
- Extracts the underlying direct XML feed URL automatically.
- Retrieves pristine 1400×1400 show cover artwork directly from Apple's CDN.

---

## 3. Hardware Firmware Integration & iTunesDB

When syncing podcast episodes to an iPod, MonoPod writes the following specific binary chunks and attributes into the device's `iTunesDB`:

```
+-----------------------------------------------------------------------------------+
|                          iTunesDB mhit Chunk (Podcast)                            |
+-------------------+---------------------------------------------------------------+
| Byte Offset       | Field & Value                                                 |
+-------------------+---------------------------------------------------------------+
| 0x14              | mediatype = 0x00000004 (Audio Podcast) or 0x00000006 (Video)  |
| 0x6C              | bookmarkTimeMs = UInt32 (Remembers playback position)         |
| 0x70              | skip_when_shuffling = 0x01 (Excludes episodes from shuffle)   |
| 0x71              | remember_playback_position = 0x01 (Preserves resume point)    |
| 0x72              | has_been_played = 0x00 (Unplayed blue dot on iPod hardware)   |
+-------------------+---------------------------------------------------------------+
```

### Specialized MHOD Chunks

To preserve podcast subscription relationships on the iPod firmware, MonoPod serializes two specialized `mhod` string descriptors inside each podcast track:
- **`mhod` Type 15 (Enclosure URL)**: The direct HTTP audio enclosure link.
- **`mhod` Type 16 (Feed RSS URL)**: The parent podcast feed URL.

When present, the iPod hardware groups episodes under the correct Podcast show title and displays the unplayed indicator dot on the device screen.
