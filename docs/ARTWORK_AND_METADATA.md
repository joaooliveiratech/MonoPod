# MonoPod Artwork & Metadata Engine

MonoPod features a clean-room, native artwork processing pipeline engineered specifically for the Apple iPod firmware. It eliminates pixel corruption, database errors, and white screen glitches by directly synthesizing raw little-endian RGB565 bitmap containers (`.ithmb`) and generating all required datasets within the binary `ArtworkDB`.

---

## 1. Smart Missing Artwork Detection & Domain-Isolated HD Finder

MonoPod continuously audits your iPod library to identify tracks and albums lacking high-resolution album covers. When missing covers are detected, an intuitive visual banner prompts you to resolve them with a single click:

![MonoPod Albums View & Missing Artwork Notification](../img/albums.png)

### Domain-Isolated Search APIs

To prevent metadata collisions (e.g., matching a music album cover to a podcast or audiobook with the same name), MonoPod enforces strict domain isolation across external metadata providers:

| Media Category | Search Provider | Resolution | Matching Heuristics |
| :--- | :--- | :--- | :--- |
| **Music Tracks & Albums** | Apple Music API & MusicBrainz / CoverArtArchive | Up to 1400×1400 HD | Artist name + Album title + Track count |
| **Audiobooks** | Apple Books Catalog | Up to 1400×1400 HD | Author name + Book title |
| **Podcasts** | Apple Podcasts Directory & Feed RSS | Up to 1400×1400 HD | Podcast feed URL / Show name |
| **Videos (Movies & Shows)** | Apple TV & iTunes Store Catalog | Up to 1080p HD | Series title + Season + Episode number |

Once discovered, high-resolution artwork is:
1. Written directly into the audio file container (`APIC` frame for ID3v2.3 MP3, `covr` atom for MP4/M4A/M4B).
2. Cached locally in `~/Library/Caches/com.antigravity.monopod/artwork/` to prevent redundant network requests.
3. Downsampled and transcoded into hardware-specific `.ithmb` formats for the connected iPod.

---

## 2. Hardware Artwork Matrix & `.ithmb` Generation

The iPod firmware does not decode JPEG or PNG files during playback. Instead, it reads pre-rendered, raw 16-bit **RGB565 little-endian** bitmap files stored under `/iPod_Control/Artwork/`.

MonoPod synthesizes all seven universal hardware formats:

```
[Source Artwork (JPEG/PNG/M4A/MP3)]
               │
               ▼
     [Aspect Fit & Resample]
   (Lanczos High-Quality Scaling)
               │
               ▼
   [16-Bit RGB565 Conversion]
 (5 bits Red, 6 bits Green, 5 bits Blue)
               │
               ▼
   [Byte Swap to Little-Endian]
        (LSB First on ARM)
               │
               ├───────────────────────────────────────────────┐
               ▼                                               ▼
   [Append to /iPod_Control/Artwork/F*.ithmb]       [Index in ArtworkDB (mhfd)]
```

### Supported Format Matrix

| Format ID | Target Resolution | Pixel Format | Target Device & Screen Mode | File Container |
| :---: | :---: | :---: | :--- | :--- |
| **1060** | 320 × 320 | RGB565 Little-Endian | iPod Classic 6G/7G & Nano 3G+ Cover Flow | `F1060_*.ithmb` |
| **1055** | 128 × 128 | RGB565 Little-Endian | iPod Classic & Nano List Views | `F1055_*.ithmb` |
| **1028** | 100 × 100 | RGB565 Little-Endian | iPod Video 5G/5.5G Now Playing & Albums | `F1028_*.ithmb` |
| **1029** | 200 × 200 | RGB565 Little-Endian | iPod Video 5G/5.5G Full-Screen Artwork | `F1029_*.ithmb` |
| **1061** | 56 × 56 | RGB565 Little-Endian | iPod Classic Grid Thumbnails | `F1061_*.ithmb` |
| **1024** | 100 × 100 | RGB565 Little-Endian | iPod Photo & Video Fallback | `F1024_*.ithmb` |
| **1027** | 50 × 50 | RGB565 Little-Endian | iPod Nano 1G/2G & Compact Lists | `F1027_*.ithmb` |

---

## 3. ArtworkDB Binary Specification

The `ArtworkDB` database is serialized as a binary file at `/iPod_Control/Artwork/ArtworkDB`. It uses the root chunk magic `mhfd` (length 132 bytes, type 2) and contains three mandatory datasets:

1. **Dataset 1 (`mhsd` Type 1 - Image List)**:
   - Contains `mhli` (Image List header).
   - Contains an `mhii` (Image Item) for every artwork image, linking correlation IDs to specific format entries (`mhni`).
   - Each `mhni` entry contains a child `mhod` Type 3 string chunk specifying the exact `.ithmb` filename (e.g., `:F1060_1.ithmb`).
2. **Dataset 2 (`mhsd` Type 2 - Album List)**:
   - Contains `mhla` (Album List header).
   - Maps album identifiers (`album_id`) to their respective primary artwork item (`mhai`).
3. **Dataset 3 (`mhsd` Type 3 - File List)**:
   - Contains `mhlf` (File List header).
   - Lists all `.ithmb` container files on disk and tracks byte allocation offsets.

### Orphan Pruning & Compaction

When tracks or albums are deleted, MonoPod marks the unreferenced artwork records and executes `pruneOrphans()`. Orphaned byte spans are safely reclaimed to prevent `.ithmb` bloat on flash-modded or original mechanical drives.

---

## 4. Hardware Lyrics Integration

MonoPod features a built-in lyrics viewer and editor that integrates directly with the iPod firmware's Click Wheel lyrics screen.

### How Lyrics Work on Hardware

On the **iPod Classic**, **iPod Video**, and **iPod Nano**, pressing the **Center Button** multiple times while on the Now Playing screen cycles through:
1. Volume scrubber
2. Scrubber bar (seek)
3. **Embedded Lyrics Screen** (full-screen scrolling text)
4. Star ratings

### File Tagging & iTunesDB Flags

To enable the hardware lyrics view:
- **MP3 Files**: MonoPod writes an ID3v2.3 `USLT` (Unsynchronized Lyric/Text Transcription) frame encoded in UTF-16LE with Byte Order Mark (`0xFF 0xFE`).
- **MP4 / M4A Files**: MonoPod writes the `©lyr` atom in the `moov.udta.meta.ilst` hierarchy, recalculating sample chunk offsets (`stco`/`co64`) to prevent container corruption.
- **iTunesDB Header**: MonoPod sets `hasLyrics = 1` at byte offset `176` of the track's `mhit` chunk in `iTunesDB`. When this bit is set, the iPod firmware displays the lyrics icon and responds to center-button presses.
