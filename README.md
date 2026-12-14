# Omelody

**Your music. Your library. Your way.**

Omelody is a planned offline-first, Rust-powered desktop music player for Linux, inspired by the Omarchy aesthetic.

## Status

**M2 complete; M3 in progress.** Omelody is a local-first player with Rust-owned GStreamer playback, persistent playlists and queue, MPRIS media-key support, album/artist discovery, search, embedded/local artwork caching, real-audio spectrum/waveform visualizers, and configurable local music folders. It incrementally refreshes selected folders without modifying source music files. Optional online artwork lookup is always manually triggered.

## Goals

- Local music library browsing and playback
- Playlists, search, metadata, ratings, and history
- Audio visualizers and customizable themes
- Synchronized lyrics and advanced playback
- Fully local operation; folders may also be used by other media software
- Long-term portable music-player syncing (Omelody Pocket)

## Proposed stack

Rust, Tauri 2, Svelte/TypeScript, SQLite, and a playback backend selected after a GStreamer feasibility spike.

## Build and run on Arch / Omarchy

Install Tauri's Linux prerequisites and GStreamer runtime plugins (package names current for Arch):

```bash
sudo pacman -S --needed webkit2gtk-4.1 gtk3 libsoup3 libayatana-appindicator base-devel \
  gstreamer gst-plugins-base gst-plugins-good gst-libav
```

For broader codec support, install the distribution packages appropriate to the formats you own and are licensed to use (commonly `gst-plugins-bad` and `gst-plugins-ugly` if available in your enabled repositories).

Then install JavaScript dependencies and start the development application:

```bash
npm install
npm run tauri dev
```

For a production bundle, run `npm run tauri build`. The application database is held in the Tauri application-data directory (normally `~/.local/share/org.omelody/` on Linux).

See [`docs/architecture.md`](docs/architecture.md) for module boundaries, schema, codec/Wayland notes, and the roadmap.

## Safety

Music folders are read-only by default. Omelody must never modify media files without explicit approval.
