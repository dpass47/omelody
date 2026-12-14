# Omelody roadmap

## M0 — Architecture and proof of concept
- [x] Verify Linux/Tauri prerequisites
- [x] Test Rust-controlled playback and codec support
- [x] Choose GStreamer and document tradeoffs
- [x] Establish architecture and design system

## M1 — First audible track
- [x] Desktop window and dark shell
- [x] Select local music directory
- [x] Discover real audio files and metadata
- [x] Display tracks
- [x] Select and play a track
- [x] Play/pause and error states
- [x] Reproducible build instructions

## M2 — Daily-driver essentials
- [x] Albums, artists, search
- [x] Seek, volume, queue, shuffle, repeat
- [x] Persistent library, settings, queue
- [x] Favorites and playlist persistence
- [x] Playlist editing UI (create, add, remove, reorder)
- [x] Incremental rescanning and file watching
- [x] MPRIS/media keys

## M3 — Personality and polish
- [x] Album and artist discovery views
- [x] Multiple local library folders with overlap-safe reconciliation
- [x] Embedded artwork cache and album-art color accents
- [x] Manual local-sidecar and iTunes artwork fallback
- [x] Follow active Omarchy accent when available
- [x] Event-driven real-audio visualizer (native GStreamer spectrum FFT → compact IPC → single WebGL2 canvas)
- [x] Bounded real-audio waveform memory, context-loss handling, and view-scoped analysis subscription
- [ ] Themes and mini-player
- [ ] Fullscreen and shader visualizations

## M4 — Power-user audio
- [ ] Lyrics and LRC syncing
- [ ] Gapless and ReplayGain
- [ ] Optional crossfade
- [ ] EQ and output device selection

## M5 — Omelody Pocket
- [ ] Device profiles and sync manifests
- [ ] Playlist/album sync
- [ ] Optional transcoding
- [ ] Portable hardware proof of concept

All unchecked items are planned, not implemented.
