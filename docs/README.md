# MonoPod Technical Documentation Index

Welcome to the comprehensive technical documentation for **MonoPod**, the native standalone Apple iPod manager for macOS.

Below is an index of all detailed guides and architectural specifications:

---

## Architecture & Hardware

- **[System Architecture & Binary Specifications](ARCHITECTURE.md)**  
  In-depth analysis of the `iTunesDB` chunk hierarchy (`mhbd`, `mhlt`, `mhit`, `mhod`, `mhlp`), `Hash58` cryptographic signature generation, `ArtworkDB` structure, and Swift 6 structured concurrency.

- **[iPod Hardware Compatibility Matrix](HARDWARE_PROFILES.md)**  
  Complete hardware catalog covering every iPod generation (Classic, Video, Mini, Nano, Photo, Shuffle), including model identifiers, Wolfson/Cirrus Logic DAC chipsets, screen resolutions, and supported media formats.

---

## Media Engines & Features

- **[Artwork, Metadata & Hardware Lyrics Engine](ARTWORK_AND_METADATA.md)**  
  Guide to the smart missing artwork detector, domain-isolated search APIs (Apple Music & MusicBrainz), raw little-endian RGB565 `.ithmb` synthesis across all 7 hardware formats, `ArtworkDB` binary datasets, and Click Wheel lyrics integration.

- **[Audiobooks Engine & Bookmarking](AUDIOBOOKS.md)**  
  Documentation on native `.m4b` container handling, library isolation from music shuffle, millisecond bookmarking (`bookmarkTimeMs`), bidirectional play count sync (`mhdp`), hardware speed controls, and the real-time background sync progress bar.

- **[Podcasts Engine & RSS Feeds](PODCASTS.md)**  
  Overview of native show and episode management, subscribing via direct RSS URLs or Apple Podcasts directory search, direct device downloading, unplayed blue dot indicators, and hardware flags.

- **[Video & Audio Conversion Pipeline](VIDEO_AND_CONVERSION.md)**  
  Technical details on Apple Silicon VideoToolbox hardware-accelerated video transcoding, 4:3 letterbox and pan-and-scan modes, subtitle burning, chapter markers, and batch audio conversion to ALAC and AAC.

---

## Maintenance & Operations

- **[Backup, Recovery, Maintenance & Reverse Sync](BACKUP_AND_MAINTENANCE.md)**  
  Procedures for exporting and restoring `iTunesDB.bak` database backups, purging thumbnail caches, extracting media libraries back to your Mac (Reverse Sync), analyzing runtime logs, and the clean installation invariant.

- **[CLI & Automation Guide](CLI_USAGE.md)**  
  Guide to using command-line shortcuts (`monopod`, `monopod-sync`), automated terminal syncing, and Makefile deployment targets.
