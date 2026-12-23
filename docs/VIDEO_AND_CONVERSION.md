# MonoPod Video & Audio Conversion Pipeline

MonoPod features an integrated media processing engine optimized exclusively for Apple Silicon (ARM64). It automatically adapts modern high-resolution audio and video files into strict hardware-compliant formats for every Apple iPod generation.

---

## 1. Video Transcoding Engine

The Apple iPod Video (5G/5.5G), iPod Classic (6G/7G), and video-capable iPod Nano (3G/4G/5G) feature hardware decoders with strict resolution, bitrate, and codec constraints. Modern 1080p, 4K, HEVC, and High Profile H.264 videos will fail to play on iPod hardware unless transcoded.

MonoPod handles this seamlessly using Apple's **VideoToolbox** framework (`VTCompressionSession`) with hardware acceleration enabled.

### Hardware Transcoding Specifications

| Hardware Profile | Target Devices | Max Resolution | Video Bitrate | Video Codec | Audio Codec | Audio Bitrate |
| :--- | :--- | :---: | :---: | :--- | :--- | :---: |
| **`ipodClassicVideo`** | iPod Video 5G/5.5G, iPod Classic 6G/7G | 640 × 480 | 1,500 kbps | H.264 Baseline L3.0 | AAC-LC Stereo | 160 kbps |
| **`ipodNano`** | iPod Nano 3G, 4G, 5G | 320 × 240 | 768 kbps | H.264 Baseline L1.3 | AAC-LC Stereo | 128 kbps |

### Aspect Ratio Modes

Modern 16:9 and 2.39:1 widescreen video content can be formatted for the iPod's 4:3 display in two ways:
1. **Letterbox (Default)**: Preserves the entire frame with black bars along the top and bottom.
2. **Pan & Scan (Center-Crop)**: Crops the left and right edges to fill the iPod's 4:3 display completely, maximizing screen utilization on 2.5-inch screens.

### Subtitle & Chapter Processing

- **Subtitles (`.srt`)**: MonoPod automatically parses SRT subtitle files, converts timestamps, cleans HTML tags, and burns them directly into the video stream for seamless display on iPod hardware.
- **Chapter Markers**: Supports standard MP4 chapter atoms (`chpl`) and FFMETADATA markers, allowing chapter skipping using the iPod's Next/Previous Click Wheel buttons.

---

## 2. Smart Audio Conversion Engine

iPod digital-to-analog converters (Wolfson and Cirrus Logic) operate at native clock frequencies of 44.1 kHz and 48 kHz. High-resolution files (e.g., 96 kHz / 192 kHz FLAC or 24-bit audio) cause playback failure, buzzing, or rapid battery drain.

MonoPod identifies incompatible or high-resolution audio and provides batch conversion via **Audio Converter (`⌥⌘C`)**:

```
[Source File: FLAC / OGG / OPUS / Hi-Res WAV / Hi-Res ALAC]
                             │
                             ▼
              [Format & Sample Rate Analysis]
                             │
            ┌────────────────┴────────────────┐
            ▼                                 ▼
   [iPod Classic / Video / Nano / Mini]    [iPod Shuffle]
   - Lossless ALAC (Apple Lossless)        - Lossy AAC-LC (256 kbps)
   - 16-bit / 44.1 kHz                     - 16-bit / 44.1 kHz
   - ID3 / MP4 Tag Preservation            - High-efficiency playback
```

### Conversion Engines & Profiles

- **Reference Encoders**:
  - **FFmpeg + Apple AudioToolbox (`aac_at`)**: Constrained VBR (`cvbr`), max quality (`-aac_at_quality 0`), SoXR/TPDF triangular dithering, EBU R128 headroom normalization, full metadata/chapters/artwork preservation, and `+faststart` atom ordering.
  - **Apple Native `afconvert` (CoreAudio fallback)**: Apple Digital Masters settings (`-s 2 -q 127 --src-complexity bats -r 127` for AAC, `alac@44100/1` for strict 16-bit ALAC).
  - **LAME MP3 (`libmp3lame`)**: High-quality 320 kbps with **ID3v2.3** tags for universal iPod 1G–7G compatibility.
- **Lossless Transcoding (ALAC 16-bit / 44.1 kHz)**:
  - Retains bit-perfect CD quality without forcing DAC resampling.
  - Recommended for iPod Classic (6G/6.5G/7G), iPod Video (5G/5.5G), iPod 4G/Photo, iPod Mini 2G, and iPod Nano (1G–7G).
- **High-Bitrate AAC (256 kbps Constrained VBR)**:
  - Transparent Apple CoreAudio psychoacoustic compression.
  - Recommended for iPod 3G, iPod Mini 1G, and iPod Shuffle (1G–4G).
- **Legacy MP3 (320 kbps ID3v2.3)**:
  - Recommended for iPod 1st and 2nd Generation (which do not decode AAC or ALAC).

### Automatic Storage Balancing (`F00` – `F19`)

The iPod firmware degrades in performance if thousands of audio files are placed inside a single directory. When transferring converted audio, MonoPod automatically hashes and distributes files evenly across `/iPod_Control/Music/F00` through `F19`, matching Apple's canonical storage structure.
