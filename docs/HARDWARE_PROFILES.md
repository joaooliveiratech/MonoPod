# iPod Hardware Compatibility and Specifications

MonoPod identifies connected devices by reading `/iPod_Control/Device/SysInfo` and matches the FireWire GUID, model number, and board revision against an internal hardware database (`iPodHardwareDatabase.swift`).

---

## 1. Supported Models Matrix

| Family | Generation | Model Numbers | Internal Code | Display Resolution | DAC Chipset | Max Audio Quality | Video Support |
|--------|------------|---------------|---------------|--------------------|-------------|-------------------|---------------|
| iPod Classic | 1st Gen (Scroll Wheel) | M8541 | `ipod_1g` | 160x128 2-bit B&W | Wolfson WM8721 | MP3 320 kbps | None |
| iPod Classic | 2nd Gen (Touch Wheel) | M8541 | `ipod_2g` | 160x128 2-bit B&W | Wolfson WM8721 | MP3 320 kbps | None |
| iPod Classic | 3rd Gen (4 Buttons) | M8976, M8946, M8948 | `ipod_3g` | 160x128 2-bit B&W | Wolfson WM8731 | MP3, AAC 320 kbps | None |
| iPod Classic | 4th Gen (Click Wheel) | M9282, M9268 | `ipod_4g` | 160x128 2-bit B&W | Wolfson WM8975 | ALAC 16-bit 48kHz, AAC, MP3 | None |
| iPod Photo / Color | 4th Gen Color | M9585, M9586, M9829 | `ipod_photo` | 220x176 16-bit Color | Wolfson WM8975 | ALAC 16-bit 48kHz, AAC, MP3 | Photos Only |
| iPod Video | 5th Gen (30GB/60GB) | MA002, MA146, MA003 | `ipod_5g` | 320x240 18-bit Color | Wolfson WM87588G | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 640x480 |
| iPod Video | 5.5th Gen Enhanced | MA444, MA446, MA448 | `ipod_5_5g` | 320x240 18-bit (High Brightness) | Wolfson WM87588G | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 640x480 + Search |
| iPod Classic | 6th Gen (80GB/160GB) | MB029, MB147, MB145 | `ipod_6g` | 320x240 24-bit Color | Cirrus Logic CS42L58 | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 640x480 |
| iPod Classic | 6.5th Gen (120GB) | MB565, MB562 | `ipod_6_5g` | 320x240 24-bit Color | Cirrus Logic CS42L58 | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 640x480 |
| iPod Classic | 7th Gen (160GB Slim) | MC297, MC293 | `ipod_7g` | 320x240 24-bit Color | Cirrus Logic CS42L58 | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 640x480 |
| iPod Mini | 1st Gen (4GB) | M9160, M9434, M9435 | `ipod_mini_1g` | 138x110 2-bit B&W | Wolfson WM8731 | ALAC 16-bit 48kHz, AAC, MP3 | None |
| iPod Mini | 2nd Gen (4GB/6GB) | M9800, M9801, M9802 | `ipod_mini_2g` | 138x110 2-bit B&W | Wolfson WM8731 | ALAC 16-bit 48kHz, AAC, MP3 | None |
| iPod Nano | 1st Gen | MA004, MA005, MA099 | `ipod_nano_1g` | 176x132 16-bit Color | Wolfson WM8975 | ALAC 16-bit 48kHz, AAC, MP3 | Photos Only |
| iPod Nano | 2nd Gen (Aluminum) | MA477, MA426, MA428 | `ipod_nano_2g` | 176x132 16-bit Color | Wolfson WM8975 | ALAC 16-bit 48kHz, AAC, MP3 | Photos Only |
| iPod Nano | 3rd Gen (Fat) | MB249, MB253, MB261 | `ipod_nano_3g` | 320x240 2" QVGA (204 ppi) | Cirrus Logic CS42L58 | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 320x240 |
| iPod Nano | 4th Gen (Curved) | MB598, MB732, MB735 | `ipod_nano_4g` | 240x320 2" QVGA (Portrait) | Cirrus Logic CS42L58 | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 320x240 + Accel |
| iPod Nano | 5th Gen (Camera) | MC027, MC031, MC034 | `ipod_nano_5g` | 240x376 2.2" TFT | Cirrus Logic CS42L58 | ALAC 16-bit 48kHz, AAC, MP3 | H.264 up to 320x240 + Camera |
| iPod Nano | 6th Gen (Touch Square)| MC525, MC688, MC689 | `ipod_nano_6g` | 240x240 1.54" Multitouch | Cirrus Logic CS42L58 | ALAC 16-bit 48kHz, AAC, MP3 | None (Clock / Fitness) |
| iPod Nano | 7th Gen (Lightning) | MD481, ME971, MKN22 | `ipod_nano_7g` | 240x432 2.5" Multitouch | Cirrus Logic | ALAC 16-bit 48kHz, AAC, MP3 | H.264 720x576 + Bluetooth |
| iPod Shuffle | 1st Gen (USB Stick) | M9724, M9725 | `ipod_shuffle_1g` | None | SigmaTel STMP3550 | AAC 320 kbps, MP3 (No ALAC) | None |
| iPod Shuffle | 2nd Gen (Clip) | MA564, MB225, MC164 | `ipod_shuffle_2g` | None | SigmaTel STMP3600 | AAC 320 kbps, MP3 (No ALAC) | None |
| iPod Shuffle | 3rd Gen (VoiceOver) | MB867, MC164, MC306 | `ipod_shuffle_3g` | None | Cirrus Logic | AAC 320 kbps, MP3 (No ALAC) | None |
| iPod Shuffle | 4th Gen (Click Wheel)| MC584, MC749, MD773 | `ipod_shuffle_4g` | None | Cirrus Logic | AAC 320 kbps, MP3 (No ALAC) | None |

---

## 2. Audio Transcoding Rules

1. **Hi-Res Audio (> 48 kHz)**:
   - iPod hardware limits the digital-to-analog converter clock to 44.1 kHz or 48.0 kHz.
   - High-resolution 88.2 kHz, 96 kHz, and 192 kHz FLAC or ALAC files will cause playback failure or static.
   - MonoPod automatically resamples audio down to 16-bit 44.1 kHz ALAC during import.
2. **Unsupported Codecs (FLAC, Ogg Vorbis, Opus)**:
   - Converted to lossless Apple Lossless Audio Codec (ALAC) for all models that support it (Classic, Video, Mini, Nano).
   - Converted to AAC-LC 256 kbps for models with flash storage that lack ALAC support (iPod Shuffle).

---

## 3. Video Transcoding Targets

- **Target `ipodClassicVideo`**:
  - Maximum dimensions: 640x480.
  - Video bitrate: 1,500 kbps (H.264 Baseline Profile L3.0).
  - Audio bitrate: 160 kbps (AAC-LC Stereo).
- **Target `ipodNano`**:
  - Maximum dimensions: 320x240.
  - Video bitrate: 768 kbps (H.264 Baseline Profile L1.3).
  - Audio bitrate: 128 kbps (AAC-LC Stereo).
