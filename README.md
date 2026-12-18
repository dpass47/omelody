# Omelody

**Your music. Your library. Your way.**

Omelody is a native, offline-first music player for Linux / Omarchy built with C++17, Qt 6 / Qt Quick, GStreamer, TagLib, and SQLite. The current source version is `1.0.1`; changes on `main` may be newer than the corresponding release. Optional online lookups are opt-in, with no accounts or API keys required.

![Omelody Library](docs/library.png)

## Screenshots

| Albums Grid | Karaoke Lyrics Stage |
| :---: | :---: |
| ![Albums Grid](docs/albums.png) | ![Karaoke Lyrics](docs/lyrics.png) |

| Private Local Listening Stats |
| :---: |
| ![Listening Stats](docs/stats.png) |

## Highlights

- **Home:** Resume the current queue, revisit recent tracks, explore a local Daily Mix and Rediscover selection, and customize section visibility, ordering, pinning, and density. Optional sections include favorites, listening trends, On This Day, milestones, genres, and album-group suggestions. Navigating Home never replaces the current queue; selecting a track starts playback.
- **Explore your genres:** Home shows up to twelve genre tag groups from local metadata, ranked by track count. Tags are shown and matched exactly as stored, including combined tags; no delimiter is assumed. Selecting one filters All songs without changing playback or the queue. Clear the genre pill or choose Browse all songs to remove the filter. Global search clears the genre filter and searches all genres. Existing Home layouts keep the new section hidden until enabled.
- **100% Offline-First & Privacy-Respecting:** Read-only TagLib indexing, local SQLite library (`0600` permissions inside `0700` data dir), and a 3-step first-run walkthrough where optional online lookups (keyless HTTPS Deezer/iTunes artwork & metadata, LRCLIB synced lyrics) are strictly opt-in.
- **Audiophile Playback Engine:** GStreamer `playbin` with gapless transitions, optional crossfade, 10-band graphic equalizer with presets, ReplayGain (`rgvolume` + `rglimiter`), PipeWire/PulseAudio live output device switching, lossless audio quality badges (`FLAC · 44.1 kHz`, `OPUS · 160 kbps`), and clean resume-position seeking.
- **Modern Desktop Library UX:** Smooth Wayland/X11 inertial wheel & touchpad scrolling, responsive Albums & Artists grids, multi-select (`Ctrl`/`Shift`-click) with floating bulk bar, right-click context menus, drag-tracks-to-sidebar-playlists, drag-to-reorder queue & playlists, smart views (Recently Played, Most Played, Recently Added, Duplicates), Track Info & opt-in Tag Editor, and M3U/M3U8 import/export.
- **Optional YouTube import:** Install `yt-dlp` and `ffmpeg`, then choose Import in the library toolbar. Audio is downloaded as MP3 directly into the chosen folder and indexed locally; optionally create a playlist. Album grouping depends on embedded metadata. Canceling keeps and imports completed tracks. Download only content you have permission to use.

- **Visualizer Studio (11 Modes) & Dedicated Karaoke Lyrics:** 60 FPS precomputed-FFT spectrum + zero-crossing oscilloscope powering Hybrid, Spectrum, Scope, Bloom, GPU GLSL Shaders (Nebula & Tunnel), Bricks, Nova, TubeAmp, Nightrider, and LED Burst — plus a dedicated full-stage synced Karaoke Lyrics screen (`L`) and compact Hyprland-friendly Mini-Player (`M`).
- **Private Local Listening Stats ("Your Wrapped, Anytime"):** Press `S` anytime for 100% offline listening time, daily activity charts, listening streaks, and clickable Top Tracks, Artists, and Albums across This Week, This Month, and All Time.
- **Single-Instance CLI & Native Omarchy Shell Bar Plugin:** Fast headless D-Bus CLI control plus a reactive Quickshell bar widget (`plugin/dante.omelody`) that appears automatically only when Omelody is running.

During a playlist import, the status shows the current item and playlist total
when the downloader provides both. This is the item's position, not a count of
successful downloads; skipped or failed items can leave fewer imported tracks.
The activity indicator does not imply a percentage. Track lists keep the
currently visible track in view when library updates refresh the model.
After an import with downloader errors, **Import report** displays up to 200
error lines (up to 1,000 characters each). They may identify videos by ID and
can contain private links. The report stays in memory only until the next import
or application exit; it is not a persistent import history.

## Library import dates

“Recently Added” uses the first import into the current library, preserved across
rescans and overlapping source folders. Libraries upgraded from schema versions
before 11 have unknown import dates for existing tracks, because earlier versions
stored the latest scan time instead. Those tracks remain in the library but are
excluded from Recently Added and sort last when sorting by date added.
Removing a track from all library sources and importing it again starts a new
import date.
Home's Recently added filter is view-only and resets to All recent additions when
Home is recreated. Today starts at local midnight, This week on Monday at local
midnight, and This month on the first at local midnight; each ends at the
snapshot time. All recent additions has no date cutoff. Unknown dates are
excluded from every filter. Home displays up to six tracks after deduplication.

## Measured listening time

Listening statistics now count observed playback progress, excluding pauses,
buffering and skipped seek distances. Time is checkpointed every five seconds
and on playback changes or normal shutdown. Older play history retains its play
counts, but its listening time is unknown and excluded from time totals.
See [measurement semantics](docs/discover/LISTENING_TIME.md) for details.

## CLI Control

```bash
omelody                     # Launch Omelody (or raise existing window)
omelody open <file|folder>  # Play an audio file, import a playlist, or scan a folder
omelody play | pause | toggle | stop
omelody next | prev
omelody status [--json]     # Print current playback status or compact JSON
```

## Keyboard Shortcuts

Discrete mouse-wheel scrolling travels 50% farther than the original default;
precision touchpad pixel scrolling is unchanged. Track lists also keep a
draggable scrollbar visible when there are more songs than fit on screen.
Album and artist grids also show a themed scrollbar only when they overflow.
In Albums, **Find split albums** suggests likely collaboration-credit splits for
review. Nothing is regrouped until you approve; see
[album grouping corrections](docs/ALBUM_GROUPING.md) for the matching limits.
When playback is paused, the player-bar spectrum fades to a static baseline
and releases its audio analysis; playback resumes the live display.
Use search (`Ctrl+F`) to find a specific track, artist, or album.
Use the chevron at the top of the sidebar to collapse it to icons for more
space; hover or focus an icon for its label. Expand it to access individual
folder and playlist shortcuts. The sidebar state lasts for the current session.

| Key | Action |
| :--- | :--- |
| `Space` | Play or pause |
| `←` / `→` | Seek backward or forward 5 seconds |
| `Ctrl+←` / `Ctrl+→` | Previous or next track |
| `Ctrl+M` | Mute or unmute |
| `Ctrl+F` | Focus library search |
| `1` – `5` | Switch library views (All songs, Albums, Artists, Favorites, Playlists) |
| `V` / `F` | Toggle Visualizer stage / Fullscreen visualizer (`C` for Studio drawer) |
| `L` | Toggle dedicated Karaoke Lyrics stage |
| `N` / `U` | Toggle Now Playing pane / Up Next queue |
| `M` | Toggle compact pop-out Mini-Player |
| `E` / `I` | Toggle 10-band Equalizer / Track Info & Tag Editor |
| `S` | Open private Listening Stats |
| `Ctrl+,` | Open Settings modal |
| `Escape` | Close overlay, exit fullscreen, clear search, or go back |
| `?` / `Q` | Show shortcuts / Quit |

## Native Omarchy Shell Bar Plugin

Install the bundled reactive MPRIS bar widget (remains hidden when Omelody is closed and appears automatically on launch):

```bash
cp -r plugin/dante.omelody ~/.config/omarchy/plugins/
omarchy plugin validate ~/.config/omarchy/plugins/dante.omelody
omarchy bar put dante.omelody --section centerBegin
omarchy-shell shell reloadPlugins
```

## Build, Test & Install

Clone the repository:

```bash
git clone https://github.com/dpass47/omelody.git
cd omelody
```

Install dependencies on **Arch Linux** (or **Omarchy**):

```bash
# Arch Linux
sudo pacman -S --needed base-devel cmake pkgconf qt6-base qt6-declarative qt6-shadertools \
  qt6-svg qt6-wayland gstreamer gst-plugins-base gst-plugins-good gst-libav taglib sqlite

# Or on Omarchy
omarchy-pkg-add base-devel cmake pkgconf qt6-base qt6-declarative qt6-shadertools \
  qt6-svg qt6-wayland gstreamer gst-plugins-base gst-plugins-good gst-libav taglib sqlite
```

Build, run the test suite (including the 10,000-track stress benchmark), and install locally:

```bash
./bin/build
./bin/test -V
cmake --install build --prefix ~/.local
```

An Arch Linux packaging recipe is also included in [packaging/PKGBUILD](packaging/PKGBUILD).

## Listening milestones

Home shows private progress based on retained local play starts and measured
listening time. Removing tracks can remove their history and reduce these totals.
Starts do not mean a track was completed. Older listening
history has no measured duration and is never estimated; time only accumulates
since duration tracking was introduced. Milestones can be hidden, pinned, or
reordered in Home customization.

## Project documentation

- [Product vision](docs/VISION.md) and [desktop roadmap](ROADMAP.md)
- [Historical project milestones](docs/PROJECT_HISTORY.md)
- [Discover status and historical audit](docs/discover/ROADMAP.md)
- [Home recommendation behavior](docs/discover/HOME_RECOMMENDATIONS.md)
- [Album grouping corrections](docs/ALBUM_GROUPING.md)
- [Performance notes](docs/discover/PERFORMANCE.md)
- [Project handoff](docs/HANDOFF.md)
- [Website and GitHub Pages](docs/WEBSITE.md)
