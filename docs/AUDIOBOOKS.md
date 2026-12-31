# MonoPod Audiobooks Engine

MonoPod provides native, first-class support for audiobooks (`.m4b`), ensuring that long-form audio is completely isolated from your music library while unlocking the specialized audiobook features built into the Apple iPod firmware.

---

## 1. Dedicated Audiobook Library & UI

In traditional sync tools, audiobooks often mix into music playlists or accidental shuffle queues. MonoPod prevents this by placing audiobooks into an independent, dedicated section of both the macOS application and the iPod firmware:

![MonoPod Audiobooks Library & Background Sync](../img/audiobooks.png)

### Key Interface Highlights

- **Duration Formatting**: Long-duration tracks are displayed in `H:MM:SS` format (e.g., `6:29:49`), with cumulative total listening time (e.g., `3 audiobooks • 13h 35m of audio`).
- **File Container Badges**: Clear `.M4B` badges distinguish native AAC bookmarkable audiobooks from standard tracks.
- **Unplayed Badges**: Tracks display real-time listening states (`Unplayed`, in-progress, or finished).
- **Background Sync Engine Bar**: The footer monitors asynchronous I/O and artwork tasks in real time without blocking UI interaction, providing live status strings, progress percentage, task details, and cancel controls.

---

## 2. Firmware Integration & iTunesDB Bookmarking

When syncing an audiobook, MonoPod configures hardware flags inside the track's `mhit` chunk within `iTunesDB`:

```
+-----------------------------------------------------------------------------------+
|                         iTunesDB mhit Chunk (Audiobook)                           |
+-------------------+---------------------------------------------------------------+
| Byte Offset       | Field & Value                                                 |
+-------------------+---------------------------------------------------------------+
| 0x14              | mediatype = 0x00000008 (Audiobook)                            |
| 0x6C              | bookmarkTimeMs = UInt32 (Playback position in milliseconds)   |
| 0x70              | skip_when_shuffling = 0x01 (Excludes file from music shuffle) |
| 0x71              | remember_playback_position = 0x01 (Resumes exactly where left)|
| 0x72              | has_been_played = 0x00 (Controls unplayed dot indicator)      |
+-------------------+---------------------------------------------------------------+
```

### Millisecond Playback Resumption (`bookmarkTimeMs`)

Unlike standard music tracks, the iPod firmware records and remembers the exact millisecond where you paused your audiobook. When you re-select the title from the iPod's Click Wheel menu, playback resumes seamlessly from that timestamp.

### Bidirectional Play Count & Bookmark Sync (`mhdp`)

When you listen to an audiobook on the road:
1. The iPod writes your new playback timestamp and updated play counts into `/iPod_Control/iTunes/Play Counts` (binary `mhdp` format).
2. When you reconnect the iPod to your Mac, MonoPod's `PlayCountsParser` reads the `mhdp` records and updates the local state.
3. If you preview the audiobook on your Mac using MonoPod's built-in player bar, the new listening position is written back to the device upon the next sync.

---

## 3. Hardware Speed Controls & macOS Preview

The `mediatype: 0x00000008` flag activates the iPod's hidden hardware speed controller:
- **On iPod Classic / Video / Nano**: While listening, select **Settings > Audiobooks > Speed** to choose:
  - **Slower** (0.75x)
  - **Normal** (1.0x)
  - **Faster** (1.25x / 1.5x)
- **On macOS MonoPod Player**: The audio preview bar includes dedicated rate buttons supporting playback speeds from **1.0x to 2.0x**.

---

## 4. Audiobook Metadata & Chapter Processing

MonoPod allows you to inspect and modify audiobook tags via the track edit sheet (`⌘I`):
- **Author & Narrator**: Mapped to Composer and Artist tags.
- **Title & Book Number**: Structured numbering preserves correct reading order.
- **Cover Art**: High-resolution square covers are fetched via the **Apple Books Catalog** or local files, written to the `.m4b` `covr` atom, and transcoded to `.ithmb` containers.
