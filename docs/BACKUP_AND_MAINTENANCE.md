# MonoPod Backup, Recovery & Maintenance

MonoPod is engineered with defensive design patterns to ensure that your iPod library, database files, and system caches remain pristine, recoverable, and protected against corruption.

---

## 1. Maintenance & Diagnostics Hub

All maintenance, recovery, and diagnostics tools are accessible via **Settings (`⌘,`) > Maintenance**:

![MonoPod Settings & Maintenance View](../img/settings.png)

---

## 2. Backup & Recovery Operations

Every time MonoPod modifies your iPod's database, it preserves previous states to prevent data loss.

### Export Library Backup (`iTunesDB.bak`)
Click **Export...** to save an immutable copy of your iPod's `iTunesDB` binary database to your Mac. This file contains the complete index of your tracks, playlists, play counts, ratings, and artwork identifiers.

### Restore Device Backup
MonoPod maintains an authentic on-device backup at:
```
/iPod_Control/iTunes/iTunesDB.bak
```
If an interrupted transfer or unexpected disconnect occurs, you can click **Restore...** to revert the iPod back to its last known good state instantly—without needing to re-transfer all music files.

### Restore from Mac Backup File
Allows you to select any previously exported `.bak` or `.xml` file from your Mac to re-populate the iPod's internal index.

---

## 3. Storage & Local Cache Management

MonoPod accelerates interface rendering by caching scaled thumbnails in macOS system directories:
- **Cache Location**: `~/Library/Caches/com.antigravity.monopod/`
- **Clearing Cache**: Click **Clear Cache...** to purge all cached artwork thumbnails. MonoPod will regenerate fresh thumbnails from the iPod on demand.
- **Automatic HD Artwork Finder**: Triggers a global background audit across your connected library, discovering missing artwork on Apple Music and MusicBrainz.

---

## 4. Reverse Sync (iPod to Mac Migration)

MonoPod allows you to easily extract tracks, playlists, audiobooks, and podcasts from an iPod back onto your Mac:

```
[iPod Storage Device]
  /iPod_Control/Music/F04/ABCD.m4a
               │
               ▼
   [Reverse Sync Pipeline]
   - Extract raw audio data
   - Parse embedded ID3 / MP4 tags
   - Restore original filenames & artwork
               │
               ├───────────────────────────────────────────────┐
               ▼                                               ▼
   [Structured Directory Export]                 [Direct Apple Music Import]
   ~/Music/MonoPod Export/                       Automated AppleScript Bridge
   └── Pink Floyd/                               Imports tracks directly into
       └── The Dark Side of the Moon/            macOS Music.app library
           └── 01 - Speak to Me.m4a
```

### Destination Organization Options:
1. **Structured Folders**: Organizes exported tracks into `Artist / Album / ## - Title.ext`.
2. **Flat Folder**: Exports all selected files into a single destination folder with clean naming.
3. **Direct macOS Music App Import**: Uses native AppleScript events to import extracted tracks directly into your Mac's Apple Music library.

---

## 5. Diagnostics & Runtime Logs

For troubleshooting, bug reporting, or device inspection:
- **Log Location**: `~/Library/Logs/MonoPod/monopod.log`
- **Inspecting Logs**: Click **Open Logs Folder...** in the Maintenance tab to open Finder directly to the active log directory.
- **Privacy Assurance**: Logs record binary database offsets, USB events, and transcode status. Logs **never** contain passwords, tokens, or personal identifiers.

---

## 6. Clean Installation & Cache Invariant

To avoid conflicts with macOS LaunchServices, Spotlight, and system icon caches:
- MonoPod installs **exclusively** to `/Applications/MonoPod.app`.
- Running `make install` executes a strict hygiene routine:
  1. Terminates any running instance (`killall MonoPod`).
  2. Removes obsolete or duplicate bundles from `/Applications/` and `~/Applications/`.
  3. Purges stale caches in `~/Library/Caches/com.antigravity.monopod`.
  4. Deletes intermediate `.app` bundles from the build directory.
  5. Re-registers the bundle in LaunchServices (`lsregister -f`).
  6. Forces system cache flushes (`qlmanage -r`, `killall Finder`, `killall Dock`).
