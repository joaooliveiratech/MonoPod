# MonoPod Architecture and Internal Design

## 1. System Overview

MonoPod is a native macOS application engineered specifically to manage Apple iPod devices without relying on iTunes or macOS Music.app. It directly interfaces with the iPod filesystem over USB Mass Storage, parses and writes proprietary binary databases (`iTunesDB`, `ArtworkDB`, `Play Counts`), applies cryptographic signatures (`Hash58`), transcodes video and audio via hardware-accelerated APIs, and keeps the UI responsive through decoupled background concurrency.

```
+-----------------------------------------------------------------------------------+
|                                  SwiftUI 6 UI                                     |
|    Sidebar | Song List | Album Grid | Video Player | Podcasts | Audiobooks        |
|                  Footer Progress Bar | Audio Preview Bar                          |
+-----------------------------------------+-----------------------------------------+
                                          |
                                          v
+-----------------------------------------------------------------------------------+
|                              AppState (@MainActor)                                |
|    State coordination, background activity tokens, optimistic UI mutations        |
+-----------------------------------------+-----------------------------------------+
                                          |
            +-----------------------------+-----------------------------+
            |                             |                             |
            v                             v                             v
+-----------------------+     +-----------------------+     +-----------------------+
|   iTunesDB Pipeline   |     |  ArtworkDB Engine     |     | Video/Audio Converters|
|   Parser & Serializer |     |  RGB565 & .ithmb      |     | VideoToolbox & FFmpeg |
|   Hash58 Signature    |     |  Multi-format Matrix  |     | ALAC / AAC Transcoder |
+-----------+-----------+     +-----------+-----------+     +-----------+-----------+
            |                             |                             |
            +-----------------------------+-----------------------------+
                                          |
                                          v
+-----------------------------------------------------------------------------------+
|                         iPod Storage Device (/Volumes/...)                        |
|   /iPod_Control/iTunes/iTunesDB             /iPod_Control/Artwork/ArtworkDB       |
|   /iPod_Control/iTunes/Play Counts          /iPod_Control/Artwork/F*.ithmb        |
|   /iPod_Control/Music/F00..F19/*.mp3/m4a    /iPod_Control/Device/SysInfo          |
+-----------------------------------------------------------------------------------+
```

---

## 2. iTunesDB Binary Specification

The iPod firmware parses a hierarchical binary format with 4-byte magic identifiers, little-endian byte ordering, and explicit header byte lengths.

### Chunk Hierarchy

- `mhbd` (Database Root): Contains version number, child dataset count (8 on modern iPods), database ID, and Hash58 signature block (offset 0x48 to 0x74).
- `mhsd` (Dataset Container): Wraps specific database domains:
  - Dataset 1 (`mhlt`): Track List containing all `mhit` items.
  - Dataset 2 (`mhlp`): Playlist List containing `mhyp` playlist records.
  - Dataset 3 (`mhla`): Album List.
  - Dataset 4: Artist List.
  - Dataset 5: Genre List.
  - Dataset 6: Composer List.
  - Dataset 7: Smart Playlist Rules.
  - Dataset 8: Audiobooks & Special Categories.
- `mhit` (Track Item): Detailed track descriptor containing:
  - Metadata IDs and timestamps (date added, date modified, release date).
  - Codec information, sample rate, bitrate, volume gain, BPM.
  - Firmware flags:
    - `mediatype`: `0x01` (Audio), `0x02` (Movie), `0x04` (Podcast Audio), `0x06` (Podcast Video), `0x08` (Audiobook), `0x20` (Music Video), `0x40` (TV Show Episode).
    - `remember_playback_position`: Enables automatic bookmarking on Click Wheel.
    - `skip_when_shuffling`: Excludes long podcasts and audiobooks from music shuffle.
    - `mark_unplayed`: Renders blue unplayed status indicator for podcast episodes.
    - `hasLyrics`: Flags presence of synced or unsynced lyrics.
    - `bookmarkTimeMs`: Playhead bookmark saved in milliseconds at offset `0x6C`.
    - `artworkID` and `artworkCount`: Correlates with entries inside `ArtworkDB`.
- `mhod` (String & Object Descriptor): Variable-length UTF-16LE text records:
  - Type 1: Title
  - Type 2: File Path (e.g., `:iPod_Control:Music:F04:ABCD.mp3`)
  - Type 3: Album
  - Type 4: Artist
  - Type 5: Genre
  - Type 6: File Extension / Codec
  - Type 7: Equalizer Preset
  - Type 8: Comment
  - Type 12: Composer
  - Type 14: TV Show Name
  - Type 15: Episode URL / Enclosure
  - Type 16: Podcast RSS Feed URL
  - Type 19: TV Episode Title
  - Type 21: TV Show Network
  - Type 22: Sort Title
  - Type 23: Sort Album
  - Type 24: Sort Album Artist
  - Type 25: Sort Composer
  - Type 31: TV Season Number

---

## 3. ArtworkDB and Hardware Pixel Format Pipeline

The iPod display hardware cannot decode JPEG or PNG in real time during list scrolling. The firmware relies on pre-rendered raw RGB565 bitmaps stored inside contiguous `.ithmb` container files referenced by `/iPod_Control/Artwork/ArtworkDB`.

### Dataset Requirements

The root header `mhfd` must declare exactly 3 datasets:
1. Dataset 1 (`mhli` Image List): Contains individual `mhii` image records. Each `mhii` holds track correlation ID (`dbid`) at offset 20 and points to `mhni` format containers.
2. Dataset 2 (`mhla` Album List): Required by firmware for album cover caching.
3. Dataset 3 (`mhlf` File List): Lists referenced `.ithmb` storage containers via `mhif` records.

### Child MHOD Descriptors in MHNI

Apple iPod firmware requires each `mhni` image container to enclose a child `mhod` (Type 3) containing the exact UTF-16LE filename of the target `.ithmb` file (e.g., `:F1028_1.ithmb`). Omitting this descriptor causes firmware to ignore the pixel data and display empty placeholder art.

### Supported Format Matrix

| Format ID | Dimensions | Color Format | Target Hardware | Primary Use |
|-----------|------------|--------------|-----------------|-------------|
| 1060      | 320x320    | RGB565 Little | iPod Classic 6G/7G, Nano 3G+ | Cover Flow & Now Playing |
| 1055      | 128x128    | RGB565 Little | iPod Classic, Nano 3G+ | List Thumbnail |
| 1028      | 100x100    | RGB565 Little | iPod Video 5G/5.5G | Now Playing & Album List |
| 1029      | 200x200    | RGB565 Little | iPod Video 5G/5.5G | Full Screen Artwork View |
| 1061      | 56x56      | RGB565 Little | iPod Classic 6G, Nano 3G | Grid Thumbnail |
| 1024      | 100x100    | RGB565 Little | iPod Photo, Video Fallback | Photo Album / Fallback |
| 1027      | 50x50      | RGB565 Little | iPod Nano 1G/2G, Video | Compact Track List |

---

## 4. Cryptographic Hash58 Signature

Starting with the iPod Classic (6th Generation) and iPod Nano (3rd Generation), Apple introduced firmware-level verification of the `iTunesDB` to prevent unauthorized third-party synchronization.

- A 64-byte signature block is stored in `mhbd` between offsets `0x48` and `0x88`.
- The key is derived deterministically from the iPod's 64-bit FireWire GUID (extracted from `/iPod_Control/Device/SysInfo`) combined with a proprietary transformation using the AES substitution box (S-Box).
- MonoPod implements this algorithm in pure Swift (`Hash58.swift`), computing a valid HMAC/SHA-1 digest over the database payload and inserting it into `mhbd` prior to flushing to disk.

---

## 5. Video Processing & Hardware Acceleration

iPod models with video playback capability (iPod Video 5G/5.5G, iPod Classic 6G/7G, iPod Nano 3G-5G) have strict limitations on video bitstream parameters:

- Maximum resolution: 640x480 (Classic, Video) or 320x240 (Nano).
- Codec: H.264 Baseline Profile Level 3.0 (no B-frames, no CABAC).
- Audio: AAC-LC stereo up to 160 kbps, 44.1 kHz or 48 kHz.

### Transcoding Pipeline

1. **Hardware Acceleration via VideoToolbox**:
   - Transcoding utilizes Apple Silicon media engines via `AVAssetWriter` and `AVVideoProfileLevelH264Baseline30`.
   - Native letterbox aspect-ratio scaling preserves source proportion with even dimensions.
   - Optional Pan & Scan center-crop to 4:3 maximizes screen area on the iPod display.
2. **FFmpeg VideoToolbox Engine**:
   - For complex containers (MKV, AVI, WMV) and files requiring hardcoded subtitle burning or chapter injection, MonoPod streams through `ffmpeg -c:v h264_videotoolbox`.
   - Video metadata (Season, Episode Number, Show Name, Summary) is embedded directly into the generated MP4 container (`tvsh`, `tven`, `tvsn`, `desc` atoms).

---

## 6. Background Concurrency & macOS App Nap Prevention

Sustained USB transfers and batch image encoding to external drives must not be interrupted when the user switches applications or minimizes the window.

### Threading Architecture

- **`@MainActor AppState`**: Serves as the single source of truth for the SwiftUI interface. All UI updates, selection states, and progress changes are published on the main thread.
- **Detached I/O Tasks**: File copying, binary parsing, and image resizing run on detached worker tasks with `.userInitiated` Quality of Service.
- **App Nap Assertion**:
  ```swift
  ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .idleSystemSleepDisabled, .latencyCritical],
      reason: "MonoPod iPod Sync"
  )
  ```
  This assertion prevents macOS from throttling CPU cores, suspending dispatch queues, or sleeping the system while disk transactions are in progress.
- **Single Persistent Footer Progress Bar**: Progress is reported centrally through `BackgroundSyncBarView` at the base of the window.

---

## 7. Reverse Sync Engine (iPod to Mac Backup)

MonoPod allows extracting tracks, audiobooks, podcasts, and video files from the iPod filesystem back to the Mac:

- **Path Resolving & De-obfuscation**: iPod firmware stores media in pseudo-random folders (`/iPod_Control/Music/F00` to `F19`) with generated 4-character filenames (e.g. `ABCD.mp3`). MonoPod maps each `iPodTrack` record from `iTunesDB` back to its physical storage path.
- **Metadata Restoration**: During export, `ReverseSyncService` and `AudioMetadataWriter` reconstruct ID3v2.3 tags (`TIT2`, `TPE1`, `TALB`, `APIC`, `USLT`) and MP4 atoms (`©nam`, `©ART`, `©alb`, `covr`, `©lyr`) directly from the parsed library database if the original file had stripped tags.
- **Apple Music Integration**: Automated AppleScript pipelines import exported files into the active macOS Apple Music library without creating duplicate files.

---

## 8. Domain-Isolated Artwork Search Pipeline

To prevent cross-pollution between media formats (e.g. searching audiobook covers returning music album art):

- **Partitioning Model (`ArtworkSearchMediaCategory`)**:
  - `music`: Queries Apple Music (`entity: "album"` / `"song"`) and MusicBrainz.
  - `audiobooks`: Queries Apple Books/Audiobook catalog exclusively (`entity: "audiobook"`). Never queries MusicBrainz or music albums.
  - `podcasts`: Queries Apple Podcasts catalog exclusively (`entity: "podcast"`).
  - `videos`: Queries Apple TV/iTunes Video catalog (`entity: "movie"` / `"tvSeason"` / `"musicVideo"`).
- **Dual Storage Persistence**: Discovered high-resolution artwork (up to 1400×1400) is embedded into the local audio/video file container (`covr` / `APIC`) and converted into raw little-endian RGB565 `.ithmb` hardware containers via `ArtworkDBWriter`.

