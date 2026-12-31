<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="img/logo-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="img/logo-light.png" />
    <img src="img/logo.png" alt="MonoPod Logo" width="160" />
  </picture>
</p>

<h1 align="center">MonoPod</h1>

<p align="center">
  <strong>Native Apple iPod Manager for macOS</strong><br />
  Standalone library management, hardware-matched audio &amp; video transcoding, artwork synthesis, podcasts, audiobooks, and reverse synchronization. Built exclusively for Apple Silicon (ARM64).
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-v0.0.1-brightgreen?style=flat-square" alt="Version v0.0.1" />
  <img src="https://img.shields.io/badge/platform-macOS%2027.0%2B-blue?style=flat-square&logo=apple" alt="macOS 27.0+" />
  <img src="https://img.shields.io/badge/architecture-Apple%20Silicon%20(ARM64)-orange?style=flat-square" alt="Apple Silicon ARM64" />
  <img src="https://img.shields.io/badge/swift-6.4-F05138?style=flat-square&logo=swift" alt="Swift 6.4" />
  <img src="https://img.shields.io/badge/tests-166%20passed%20%2F%2026%20suites-brightgreen?style=flat-square" alt="Tests" />
  <img src="https://img.shields.io/badge/telemetry-zero-success?style=flat-square" alt="Zero Telemetry" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-lightgrey?style=flat-square" alt="MIT License" /></a>
</p>

<p align="center">
  <img src="img/demo.gif" alt="Tour of MonoPod: songs, albums, artists, playlists, smart playlists, podcasts, audiobooks, videos, disk health and maintenance" width="760" />
</p>

<p align="center">
  <a href="img/demo.mp4">Watch in full quality (MP4)</a>
</p>

---

## A look inside

| | |
|:---:|:---:|
| <img src="img/songs.png" alt="Songs table with format, bitrate, lyrics and duration"><br>**Songs**: sortable table with format, bitrate, lyrics and duration, plus a built-in preview player | <img src="img/albums.png" alt="Album grid with covers"><br>**Albums**: cover grid or list, with one-click search for missing artwork |
| <img src="img/artists.png" alt="Artist list next to a discography"><br>**Artists**: two-pane explorer with the full discography and every song | <img src="img/playlists.png" alt="Music playlists with covers"><br>**Playlists**: music, video and smart playlists in the same layout |
| <img src="img/smart-playlist.png" alt="Smart playlist editor with templates and rules"><br>**Smart playlists**: templates and custom rules written in the native iPod format | <img src="img/podcasts.png" alt="Podcast shows with unplayed badges"><br>**Podcasts**: RSS and Apple Podcasts shows with unplayed badges |
| <img src="img/audiobooks.png" alt="Audiobook grid with listening progress"><br>**Audiobooks**: listening progress shared with the iPod bookmarks | <img src="img/videos.png" alt="Movies, TV shows and music videos"><br>**Videos**: movies, TV shows and music videos, converted for each iPod model |

<p align="center">
  <img src="img/disk-health.png" alt="Disk health inspector with S.M.A.R.T. attributes and surface scan" width="680" /><br />
  <strong>Disk health</strong>: S.M.A.R.T. attributes and a read-only surface scan
</p>

<p align="center">
  <img src="img/settings.png" alt="Maintenance settings with backup, duplicates, Sound Check and orphaned files" width="680" /><br />
  <strong>Settings</strong>: backup and restore, duplicate cleaner, Sound Check and orphaned file recovery
</p>

The video and screenshots are captured directly from the real SwiftUI interface with a fictional library. Regenerate them anytime with `make tour` (requires `ffmpeg` and `uv`).

---

## Overview

Modern versions of macOS provide limited, inflexible synchronization for legacy Apple iPod hardware. **MonoPod** is an independent, native desktop application engineered specifically to manage classic iPod devices without relying on iTunes or the macOS Music app.

MonoPod directly interfaces with the iPod filesystem over USB Mass Storage, parsing and serializing proprietary binary formats (`iTunesDB`, `ArtworkDB`, `Play Counts`), computing cryptographic signatures (`Hash58`), synthesizing hardware-specific raw little-endian RGB565 bitmap thumbnails (`.ithmb`), and transcoding media files using Apple Silicon hardware acceleration.

---

## Key Features

### 1. Music Library & Native Apple macOS Design
- **Human Interface Guidelines (HIG)**: Designed to look and feel like an official first-party Apple application, utilizing native materials (`.ultraThinMaterial`, `.regularMaterial`), Liquid Glass accents, and standard San Francisco typography.
- **Dynamic Dual View Modes**: Seamlessly toggle between a detailed **List View** (with format, bitrate, and duration badges) and a responsive **Grid View** displaying album artwork cards.
- **Instant Search & Filtering**: Real-time filtering across track titles, artist names, and albums with zero UI lag.
- **Quick Audio Preview Player**: Press `Space` on any track to preview audio immediately inside macOS without interrupting the current device state.
- **Dynamic Smart Playlists Engine**: Create and manage hardware-native smart playlists including *Recently Added* (last 30 days), *Top 50 Most Played* (dynamically updated via iPod `Play Counts`), *5-Star Favorites*, *80s & 90s Flashback*, and custom rules with live matching previews.
- **Storage Balancing**: Automatically hashes and distributes transferred files across `/iPod_Control/Music/F00` through `F19` to optimize directory access on flash-modded (CF / SD / iFlash) and mechanical hard drives.

---

### 2. Artist Discography & Album Browsing
- **Two-Pane Artist Explorer**: Dedicated master-detail navigation with an alphabetical artist list on the left and full discography breakdowns on the right.
- **Album Grid & Statistics**: Displays total album counts, track tallies, cumulative listening duration, and chronological album release cards.

---

### 3. Hardware Artwork Engine & Domain-Isolated HD Finder
- **Smart Missing Artwork Detector**: Automatically scans the connected iPod and alerts you when tracks or albums lack high-resolution covers.
- **1-Click Artwork Discovery**: Fetches pristine covers (up to 1400×1400) directly from Apple Music and MusicBrainz / CoverArtArchive.
- **Domain-Isolated Search**: Prevents cross-domain pollution by partitioning queries:
  - *Music*: Apple Music API & MusicBrainz.
  - *Audiobooks*: Apple Books Catalog.
  - *Podcasts*: Apple Podcasts Directory.
  - *Videos*: Apple TV & iTunes Store Catalog.
- **Raw RGB565 `.ithmb` Synthesis**: Generates byte-perfect little-endian 16-bit RGB565 bitmap containers for all 7 universal iPod hardware formats:
  - `Format 1060` (320×320): iPod Classic 6G/7G & Nano 3G+ Cover Flow.
  - `Format 1055` (128×128): iPod Classic & Nano list views.
  - `Format 1028` (100×100): iPod Video 5G/5.5G Now Playing & album lists.
  - `Format 1029` (200×200): iPod Video 5G/5.5G full-screen artwork view.
  - `Format 1061` (56×56): iPod Classic grid thumbnails.
  - `Format 1024` (100×100): iPod Photo & Video fallback.
  - `Format 1027` (50×50): iPod Nano 1G/2G & compact lists.
- **Full ArtworkDB Generation**: Writes all 3 mandatory datasets (`mhfd` image list, album list, file list) with child `mhod` Type 3 descriptors.
- *Detailed Guide: [Artwork, Metadata & Hardware Lyrics Engine](docs/ARTWORK_AND_METADATA.md)*

---

### 4. Dedicated Audiobooks Engine (`.m4b`)
- **Library Isolation**: Audiobooks are kept strictly separate from music albums and playlists, preventing accidental playback during music shuffle.
- **Millisecond Bookmarking**: Configures `bookmarkTimeMs` at byte offset `0x6C` in `iTunesDB`, allowing the iPod Click Wheel firmware to resume exactly where you left off.
- **Bidirectional Play Count Synchronization**: Parses `/iPod_Control/iTunes/Play Counts` (`mhdp`) to sync listening history between the iPod and your Mac.
- **Hardware Speed Controls**: Enables the iPod's native speed selector (Normal, Faster, Slower) and 1.0x–2.0x playback controls in the macOS preview bar.
- *Detailed Guide: [Audiobooks Engine & Bookmarking](docs/AUDIOBOOKS.md)*

---

### 5. Native Podcasts Manager (RSS & Apple Podcasts)
- **Hierarchical Navigation**: Clean two-tier organization separating Shows from individual Episodes.
- **Flexible Subscription Options**:
  - Direct RSS feeds (Libsyn, Transistor, Anchor, Substack, open XML/RSS).
  - Apple Podcasts directory search via the iTunes Lookup API.
- **Direct Device Download**: Fetches audio files and channel artwork directly to the iPod filesystem.
- **Iconic Unplayed Indicators**: Configures `mediatype: 0x00000004`, `skip_when_shuffling`, `remember_playback_position`, and sets the firmware's hardware blue unplayed dot (`has_been_played = 0`).
- *Detailed Guide: [Podcasts Engine & RSS Feeds](docs/PODCASTS.md)*

---

### 6. Video Transcoding & Hardware Acceleration
- **Apple Silicon VideoToolbox**: Hardware-accelerated transcode pipeline (`VTCompressionSession`) converting modern video to strict iPod hardware standards.
- **Hardware Target Profiles**:
  - *iPod Classic & Video 5G/5.5G*: H.264 Baseline Profile L3.0 up to 640×480 at 30 fps, AAC-LC stereo audio.
  - *iPod Nano 3G/4G/5G*: H.264 Baseline Profile L1.3 up to 320×240 at 30 fps.
- **Aspect Ratio Control**: Proportional Letterbox or 4:3 Pan & Scan center-crop.
- **Subtitles & Chapters**: Automatic SRT subtitle burning and chapter marker preservation.
- **Native Preview**: Integrated macOS `AVPlayerView` preview player.
- *Detailed Guide: [Video & Audio Conversion Pipeline](docs/VIDEO_AND_CONVERSION.md)*

---

### 7. Smart Audio Converter
- **Incompatible Format Detection**: Automatically flags FLAC, Ogg Vorbis, Opus, WAV, and high-resolution files exceeding 48 kHz.
- **Hardware-Matched Profiles**:
  - *Lossless ALAC (Apple Lossless 16-bit 44.1 kHz)*: Recommended for iPod Classic, Video, Mini, and Nano.
  - *High-Bitrate AAC-LC (256 kbps)*: Optimized for flash-constrained iPod Shuffle devices lacking ALAC decoding.
- *Detailed Guide: [Video & Audio Conversion Pipeline](docs/VIDEO_AND_CONVERSION.md)*

---

### 8. Reverse Sync (iPod to Mac Recovery)
- **Device-to-Mac Migration**: Effortlessly extract songs, playlists, audiobooks, and podcasts from an iPod back onto your Mac.
- **Organization Modes**:
  - Structured folders (`Artist / Album / Track.ext`).
  - Flat destination folder.
  - Direct automated import into the macOS Apple Music app library via AppleScript events.
- **Tag Restoration**: Re-embeds full ID3v2.3 tags, `covr` artwork, and embedded lyrics during extraction.
- *Detailed Guide: [Backup, Recovery, Maintenance & Reverse Sync](docs/BACKUP_AND_MAINTENANCE.md)*

---

### 9. Hardware Lyrics Editor & Viewer
- **Click Wheel Hardware Support**: Pressing the Center Button on the iPod Now Playing screen cycles directly to full-screen scrolling lyrics.
- **Dual Container Tagging**: Writes ID3v2.3 `USLT` frames (UTF-16LE with BOM) for MP3 files and `©lyr` atoms with chunk offset adjustment (`stco`/`co64`) for M4A/MP4 containers.
- **iTunesDB Flags**: Sets `hasLyrics = 1` at byte offset 176 in `mhit`.
- **Integrated Editor**: Live lyrics viewer and editor with line and character counters.

---

### 10. Sound Check (EBU R128) & Hardware Volume Adjustment
- **ITU-R BS.1770-4 / EBU R128 Loudness Normalization**: Measures integrated loudness on import or in background batch, writing the authentic `soundCheck` gain value (offset `0x4C` in `mhit`) so the iPod firmware levels audio when `Settings ▸ Sound Check` is enabled.
- **Hardware Volume Adjustment (-100% to +100%)**: Configure digital DSP volume scaling per track (offset `0x40` in `mhit`), allowing attenuation down to -12 dB for sensitive IEMs and low-impedance earphones.

---

### 11. Duplicate Song Detector & 1-Click Cleaner
- **Cryptographic File Matching**: Scans audio files in `/iPod_Control/Music/F00`–`F49` using buffered SHA-256 to detect identical duplicate files taking up storage.
- **Smart Metadata Matching**: Identifies tracks sharing normalized titles with approximate durations (within ±3.5 seconds) and matching or compatible artists.
- **Intelligent Keeper Heuristic**: Automatically designates the highest-fidelity version (lossless/higher bitrate, larger filesize, artwork presence) as the original to preserve, while selecting redundant copies for deletion.
- **1-Click Safe Removal**: Deletes duplicate audio files from the device, cleans track IDs from playlists and `iTunesDB`, and updates storage without touching the keeper track.

---

### 12. Disk Health & S.M.A.R.T. Inspector (HDD / Flash Integrity)
- **S.M.A.R.T. Attribute Reading**: Inspects vital drive health indicators via device commands, I/O subsystems, and diagnostic records (`Reallocated Sectors`, `Pending Sectors`, `Power-On Hours`, `Temperature`, `Retracts`, and `Start/Stop Cycles`).
- **Mechanical HDD vs. Flash Mod Detection**: Distinguishes original 1.8" mechanical hard drives (Toshiba/Hitachi) from modern solid-state modifications (iFlash Quad/Dual/Solo, SD/microSD, CF, mSATA SSD).
- **Proactive Drive Failure Warnings**:
  - *Healthy (0 Reallocs, 0 Pending)*: Confirms 100% integrity of iFlash SD cards or healthy mechanical platters.
  - *Warning (>0 Reallocs)*: Alerts to isolated remapped bad sectors and recommends periodic backups.
  - *Critical (Pending Sectors > 0 or High Reallocs)*: Flags imminent platter degradation, skippable tracks, and impending data loss before the drive fails permanently.
- **Surface Read Integrity Scan**: Performs safe, non-destructive sample block read benchmarks across storage to measure latency, throughput (MB/s), and detect unreadable I/O blocks.
- **On-Device Diagnostic Assistant**: Guided walkthrough for entering hardware diagnostic mode on the iPod (`Menu + Center` ▸ `Rewind + Center` ▸ `IO > HardDrive > HDSMARTData`) with direct persistence to `/iPod_Control/Device/HDSMARTData.txt`.

---

### 13. Cryptographic Hash58 Engine
- Clean-room Swift implementation of SHA-1 and AES S-Box key derivation.
- Authenticates the `iTunesDB` against the device's 64-bit FireWire GUID.
- Prevents database rejection on 6th and 7th generation iPod Classic and 3rd/4th/5th generation iPod Nano models.
- *Detailed Guide: [System Architecture & Binary Specifications](docs/ARCHITECTURE.md)*

---

### 14. Safety, Backup, Recovery & Maintenance
- **Immutable Database Backups**: Export `iTunesDB.bak` copies to your Mac with a single click.
- **On-Device Instant Recovery**: Revert to the authentic `/iPod_Control/iTunes/iTunesDB.bak` on device if an interrupted sync occurs.
- **Cache Management**: Instant clearing of scaled thumbnail caches (`~/Library/Caches/com.antigravity.monopod`).
- **Runtime Diagnostics**: Dedicated logs written to `~/Library/Logs/MonoPod/monopod.log`.
- *Detailed Guide: [Backup, Recovery, Maintenance & Reverse Sync](docs/BACKUP_AND_MAINTENANCE.md)*

---

### 15. Modern Concurrency & System Hygiene
- **Swift 6 Strict Concurrency**: Fully asynchronous background processing (`async/await`, `actor`, `@MainActor`).
- **Zero UI Freezes**: Audio/video decoding, disk I/O, RSS parsing, and cryptographic hashing are strictly prohibited on the main thread.
- **macOS App Nap Prevention**: Uses `ProcessInfo.beginActivity` to prevent system sleep and transfer interruptions during active syncs.
- **Twin Geometry App Icons**: Geometric twin icons for Dark Mode (Midnight Obsidian) and Light Mode (Platinum Silver) with a live Dock switcher in Settings.
- **Zero Telemetry**: Zero tracking, zero analytics, and zero credentials stored in plain text. The network is used only to find artwork, lyrics and metadata, and to fetch podcasts.

---

## Keyboard Shortcuts & Commands

MonoPod integrates seamlessly with the macOS Menu Bar:

| Menu | Command | Shortcut | Description |
| :--- | :--- | :---: | :--- |
| **File** | New Playlist | `⌘N` | Create a new music playlist |
| | New Smart Playlist | `⇧⌘N` | Create a dynamic smart playlist with rules |
| | New Video Playlist | `⌥⌘N` | Create a new video playlist |
| | Import Media | `⌘O` | Open Finder file picker to import tracks |
| | Convert Audio | `⌥⌘C` | Open the smart audio conversion modal |
| | Reverse Sync | `⌥⌘E` | Open the device-to-Mac extraction modal |
| | Find Duplicates | `⌥⌘D` | Scan iPod for duplicate songs and identical files |
| **Edit** | Select All | `⌘A` | Select all items in current view |
| | Deselect All | `⇧⌘A` | Clear current selection |
| | Get Info / Edit | `⌘I` | Open metadata and lyrics editor sheet |
| **View** | View as List | `⌘1` | Switch to table list view |
| | View as Grid | `⌘2` | Switch to album cards grid view |
| | Search | `⌘F` | Focus the library search bar |
| | Go to Section | `⌥⌘1` – `⌥⌘6` | Jump directly to Songs, Artists, Albums, etc. |
| | Refresh | `⌘R` | Reload device library from disk |
| **Controls** | Play / Pause Preview | `Space` | Play or pause audio preview |
| | Next Track | `⌘]` | Advance audio preview queue |
| | Previous Track | `⌘[` | Return to previous preview track |
| | Sync Library | `⌘S` | Write pending changes and generate Hash58 |
| | Find HD Covers | `⌥⌘H` | Launch missing artwork scanner |
| | Eject iPod | `⌘E` | Safely unmount and flush device buffers |
| **App** | Settings | `⌘,` | Open Preferences & Maintenance |

---

## Installation

### Build from Source

#### System Requirements
- **Operating System**: macOS 27.0 or newer.
- **Processor**: Apple Silicon exclusively (M1 / M2 / M3 / M4 / M5 or newer, ARM64 architecture).
- **Build Tools**: Xcode with the Swift 6.4 toolchain.
- **Optional**: `ffmpeg` (for subtitle burning and specialized video containers).

#### Building and Installing

Clone the repository and run the standard install target:

```bash
git clone https://github.com/joaooliveiratech/MonoPod.git
cd MonoPod
make install
```

### What `make install` Does (Clean Installation Invariant):
1. Compiles the optimized release binary (`arm64-apple-macos`).
2. Builds the complete macOS application bundle (`MonoPod.app`).
3. Signs the bundle with hardened runtime and required entitlements.
4. Cleans any previous or duplicate installations in `/Applications/` and `~/Applications/`.
5. Cleans stale application caches (`~/Library/Caches/com.antigravity.monopod`).
6. Installs exclusively to `/Applications/MonoPod.app` and removes intermediate bundles from the repository.
7. Registers CLI shortcuts (`MonoPod`, `monopod`) in `~/.local/bin`.
8. Re-registers the bundle in LaunchServices (`lsregister -f`) and flushes system icon caches.

---

## Documentation Directory

Explore the complete technical specifications and user guides in the [`docs/`](docs/) directory:

- 📖 **[Documentation Index](docs/README.md)**: Master index of all technical documentation.
- 🏗️ **[System Architecture & Binary Specifications](docs/ARCHITECTURE.md)**: Deep dive into `iTunesDB` chunks, `Hash58`, `ArtworkDB`, and threading models.
- 🎨 **[Artwork, Metadata & Hardware Lyrics Engine](docs/ARTWORK_AND_METADATA.md)**: Missing cover detection, RGB565 `.ithmb` formats, and lyrics integration.
- 📚 **[Audiobooks Engine & Bookmarking](docs/AUDIOBOOKS.md)**: `.m4b` container handling, millisecond bookmarks, and speed controls.
- 🎙️ **[Podcasts Engine & RSS Feeds](docs/PODCASTS.md)**: Subscriptions, Apple Podcasts directory lookup, and unplayed indicators.
- 🎬 **[Video & Audio Conversion Pipeline](docs/VIDEO_AND_CONVERSION.md)**: VideoToolbox hardware transcode, 4:3 modes, subtitles, and ALAC/AAC conversion.
- 🛡️ **[Backup, Recovery, Maintenance & Reverse Sync](docs/BACKUP_AND_MAINTENANCE.md)**: `iTunesDB.bak` workflows, reverse sync extraction, and troubleshooting.
- 📟 **[iPod Hardware Compatibility Matrix](docs/HARDWARE_PROFILES.md)**: Detailed specifications, DAC chipsets, and capabilities for every iPod generation.
- 💻 **[CLI & Automation Guide](docs/CLI_USAGE.md)**: Using `monopod` from the terminal and Makefile targets.

---

## Project Structure

```
MonoPod/
├── Package.swift                  # Swift Package Manager manifest (Swift 6.4, macOS 27+)
├── Makefile                       # Build, test, tour, icon, and clean install targets
├── Resources/                     # AppIcon (Dark/Light .icns & .iconset), Info.plist, Entitlements
├── Sources/
│   └── MonoPod/
│       ├── App/                   # MonoPodApp, AppDelegate, AppState coordinator, Tour capture (debug only)
│       ├── Domain/                # Data models, iPod hardware catalog, navigation, app version
│       ├── Infrastructure/        # Localization (EN/PT), logging, networking, media and caching utilities
│       ├── Presentation/
│       │   ├── DesignSystem/      # Theme tokens, Liquid Glass controls, shared library components
│       │   ├── Components/        # Track and video rows, grids, menus, player bar
│       │   └── Views/             # Shell, Library, Modals, Settings
│       └── Services/
│           ├── Artwork/           # ArtworkDB, cover search, bounded cover cache
│           ├── Audio/             # Conversion, tags, lyrics, loudness, preview player
│           ├── Device/            # iPod detector, SysInfo parser, disk health
│           ├── iTunesDB/          # Parser, writer, chunks, Hash58 crypto, Play Counts
│           ├── Library/           # Import, duplicates, reverse sync, maintenance
│           ├── Playlist/          # Playlist services
│           ├── Podcasts/          # Feeds, directory lookup, downloads
│           └── Video/             # Conversion, metadata, chapters, subtitles
├── scripts/                       # Icon generation, demo tour, publishing
├── Tests/                         # 166 unit and integration tests across 26 test suites
├── img/                           # Screenshots, application icons, and logo assets
└── docs/                          # Comprehensive technical documentation and user guides
```

---

## Testing

Run the automated test suite:

```bash
make test
```

All 166 unit and integration tests across 26 test suites run via `swift test --arch arm64`, verifying:
- `iTunesDB` chunk serialization and byte-exact roundtrip parsing.
- Cryptographic `Hash58` signatures against FireWire GUIDs.
- RGB565 little-endian color conversions and `.ithmb` multi-format synthesis.
- Audiobook millisecond bookmarking (`bookmarkTimeMs`) and library isolation.
- Podcast XML/RSS feed parsing and Apple Podcasts directory resolution.
- Video aspect ratio calculations, SRT subtitle parsing, and VideoToolbox profiles.
- Reverse sync directory structures and metadata extraction.

---

## License

MonoPod is released under the **[MIT License](LICENSE)**.
