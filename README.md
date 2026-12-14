# Omelody

**Your music. Your library. Your way.**

Omelody is a native, offline-first music player for Linux built with C++, Qt 6 / Qt Quick, GStreamer, TagLib, and SQLite. It follows the active Omarchy theme palette, Hyprland corner rounding, and desktop language live.

## Features

- **Offline-first & non-destructive:** Indexes local music folders read-only and watches them for changes without ever modifying media files.
- **Native playback & real audio analysis:** Event-driven GStreamer `playbin` engine with a zero-copy pass-through PCM tap feeding a 60 FPS 64-band logarithmic FFT spectrum and zero-crossing-stabilized PCM oscilloscope (Hybrid, Spectrum, Scope, and Radial Bloom modes, plus fullscreen).
- **Library browsing:** Virtualized All Songs, Albums (with disc/track ordering and `album_artist` grouping), Artists, Favorites, editable Playlists, live search, and a persistent Queue drawer.
- **Desktop integration:** Event-driven MPRIS2 (`org.mpris.MediaPlayer2.omelody`), xdg-desktop-portal folder picker, live Omarchy theme (dark & light), and live i18n.
- **Optional manual artwork lookup:** Embedded and local sidecar (`cover`/`folder`/`front`/`album`) artwork stay offline; an explicit button in Settings can fetch missing album covers from Apple's public iTunes Search API and cache them locally.

## Keyboard Shortcuts

| Key | Action |
| :--- | :--- |
| `Space` | Play or pause |
| `←` / `→` | Seek backward or forward 5 seconds |
| `Ctrl+←` / `Ctrl+→` | Previous or next track |
| `Ctrl+M` | Mute or unmute |
| `Ctrl+F` | Focus library search |
| `1` – `7` | Switch library views |
| `U` | Show or hide the queue |
| `L` | Show or hide synchronized lyrics |
| `M` | Toggle compact mini-player |
| `E` | Show or hide the 10-band equalizer |
| `I` | Inspect or edit current track tags |
| `F` | Toggle fullscreen visualizer |
| `Escape` | Exit fullscreen, close search, or go back |
| `?` | Show or hide keyboard shortcuts |
| `Q` | Quit |

## Build & Test

Dependencies on Arch / Omarchy:

```bash
omarchy-pkg-add base-devel cmake qt6-base qt6-declarative qt6-svg qt6-wayland \
  gstreamer gst-plugins-base gst-plugins-good gst-libav taglib sqlite
```

Build, test, and install locally for the app launcher:

```bash
./bin/build
./bin/test
cmake --install build --prefix ~/.local
```
