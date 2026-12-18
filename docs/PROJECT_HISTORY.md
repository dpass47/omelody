# Omelody Project History

The completed milestones below describe the historical path to v1.0.0, not a
current release or performance guarantee. The source version is currently
`1.0.1`; see the [current roadmap](../ROADMAP.md) and
[handoff](HANDOFF.md) for next steps.

## Foundation (`v0.2.0` — Complete)

- [x] Native C++ / Qt 6 / Qt Quick desktop shell following Omarchy themes (dark & light), Hyprland rounding, and live i18n
- [x] Persistent WAL-mode SQLite library with multi-source reconciliation and stable queue item IDs
- [x] Read-only incremental TagLib 2.3 scanner with embedded/sidecar artwork cache and album-art accents
- [x] Event-driven GStreamer playback with zero-copy PCM tap, 64-band log FFT, and real PCM oscilloscope (4 modes + fullscreen)
- [x] Virtualized All Songs, Albums + detail, Artists + detail, Favorites, Playlists, live Search, and Queue drawer
- [x] Event-driven MPRIS2, `xdg-desktop-portal` folder picker, recursive filesystem watcher, and manual iTunes artwork fallback
- [x] Offscreen unit & real-window UI test suite (`./bin/test`) and local launcher installation

---

## Milestone 1 — Audiophile Playback & Audio Engine Hardening (`v0.3.0` — Complete)

- [x] Gapless playback via GStreamer `about-to-finish` pre-queuing and `STREAM_START` transitions
- [x] Optional smooth crossfade (mutually exclusive with gapless, documented tradeoff)
- [x] 10-band graphic equalizer (`equalizer-10bands`) with built-in presets and persisted custom curves
- [x] ReplayGain (`rgvolume` + `rglimiter`: Off / Track / Album modes with preamp)
- [x] Audio output device discovery & live switching (`GstDeviceMonitor` for PipeWire/PulseAudio)
- [x] Session resume position persistence and play history / play count tracking

## Milestone 2 — Library Power Tools, Metadata & Playlists (`v0.4.0` — Complete)

- [x] Sorting & filtering across All Songs, Albums, Artists, and Favorites (Title, Artist, Album, Year, Duration, Date Added, Play Count)
- [x] Extended metadata indexing (Year, Genre, Codec, Bitrate, Sample Rate) and Track Info inspector
- [x] Explicit opt-in Tag Editor dialog (media files remain strictly read-only unless user explicitly saves edits)
- [x] Smart views: Recently Played, Most Played, Recently Added, and Duplicate Track Detector
- [x] Playlist & Queue UX: reordering, playlist renaming, 2×2 album cover collages, M3U/M3U8 import & export
- [x] MusicBrainz Cover Art Archive + iTunes artwork fetcher with live progress, cancel, manual cover picker, and orphan cache cleanup

## Milestone 3 — Lyrics, Visual Polish & GPU Shaders (`v0.5.0` — Complete)

- [x] Synchronized Lyrics (embedded `USLT`/`LYRICS` and sidecar `.lrc`) with auto-scrolling and click-to-seek
- [x] Compact Mini-Player mode (`M`) tailored for Hyprland floating/tiling
- [x] Qt 6 RHI GLSL `ShaderEffect` (`.qsb`) MilkDrop-inspired audio-reactive visualizer presets + fullscreen HUD + reduced-motion support
- [x] Optional desktop track-change notifications (`org.freedesktop.Notifications`) suppressed while focused

## Visual Polish, Theme Customizer & Fast Artwork (`v0.6.0` — Complete)

- [x] Unified monochrome Lucide-style vector icon system (`Icon.qml`) across sidebar, track rows, transport bar, drawers, and mini-player
- [x] Appearance & Theme Customizer in Settings: Desktop / Dark / AMOLED / Light modes, curated accent swatches + custom `#RRGGBB` hex picker, and Album-Art Ambient Glow toggle (persisted via SQLite migration v5)
- [x] Spotify / Apple Music-inspired UI polish: ambient album-art header wash, hover-revealed Play overlays on album cards, tinted gradient Hero Headers on Album/Artist/Playlist detail views, `SleekSlider` seek/volume bars, and collapsible right-side `NowPlayingPane` (`N`)
- [x] Fast 6-worker concurrent artwork fetcher (`Deezer Album → iTunes Album → iTunes Song`) with primary-artist extraction, edition/single/feature stripping, punctuation-title preservation, and fuzzy word-overlap matching

## Synced Lyrics & Unknown-Album Metadata Matcher (`v0.7.0` — Complete)

- [x] LRCLIB (`lrclib.net`) synced `.lrc` lyrics fetcher with automatic live follow-along fetching on playback, 6-worker concurrent library batch fetch, and local cache (`~/.local/share/omelody/lyrics/`)
- [x] One-click **Fetch synced lyrics** button & refresh control in `LyricsPane.qml`, plus **Auto-fetch synced lyrics** toggle in Settings (SQLite migration v6)
- [x] Unknown-album metadata matcher (`MetadataMatcher`) backed by duration-verified Deezer Track + iTunes Song search with `Artist - Title` filename parsing — links untagged tracks to their real album, album artist, year, track number, and cover art without modifying source files
- [x] Batch **Match unknown albums** action in Settings and per-track **Match album online** button inside `TrackInfoDialog.qml`

## Visualizer Studio (`v0.8.0` — Complete)

- [x] Collapsible **Visualizer Studio** customization bar (`Customize` button or `V` on Visualizer page) persisted via SQLite migration v8
- [x] 9 live color palettes (`Album`, `Theme`, `Neon`, `Sunset`, `Aurora`, `Inferno`, `Ocean`, `Prism` animated rainbow, and `Custom` `#RRGGBB` hex) driving Spectrum, Hybrid, Scope, Bloom, Nebula, and Tunnel
- [x] 4 visual styles (`Smooth`, `Mirror`, `LED`, `Neon glow`), live `Reactivity` gain slider (`0.4×`–`2.2×`), and toggles for `Peaks` (including radial peak dots in Bloom), `Spin` (audio-reactive Bloom rotation), and `Stage glow`
- [x] Full 11-mode Visualizer lineup: all 6 original Omelody modes (**Hybrid**, **Spectrum**, **Scope**, **Bloom**, **Nebula**, **Tunnel**) plus native 60 FPS C++ ports of your cliamp visualizers & plugins (**Bricks**, **Nova** concentric 10-band Braille Light Wall with toward-center dot accretion & kick flare, **TubeAmp** 10-band vintage glowing vacuum-tube amplifier with amber→red overdrive filaments, `●` peaks, VU bars & `32..16k` labels, **Nightrider** K.I.T.T. center-expanding voice box + ping-pong idle scanner sweep, and **LED Burst** horizontal stereo center-out LED matrix with peak hold)
- [x] Toggleable concert-style **Synced Lyrics Overlay** over every visualizer mode (and Fullscreen) with smooth pop-and-fade animations and previous/active/next line preview

## Polish, Ergonomics, Stats & Security Hardening (`v0.9.1` – `v0.9.8` — Complete)

- [x] Unified sleek animated button system (`SleekButton`, `SleekIconButton`), smooth inertial scrolling (`SmoothWheelScroll`), and responsive breakpoints across all views
- [x] Streamlined 5-item Library sidebar, floating Settings modal (`Ctrl+,`), bottom-bar Visualizer stage + live mini spectrum ribbon, and dedicated mutually-exclusive Karaoke Lyrics stage (`L`)
- [x] Desktop Mouse & Queue Overhaul: true Fisher-Yates shuffled "Up next" queue with unshuffle restore, audio quality & lossless signal badges, right-click context menus, `Ctrl`/`Shift` multi-select + floating bulk bar, drag-to-sidebar-playlists, drag-to-reorder playlists & queue, and 1-click folder filtering
- [x] Private 100% local Listening Stats ("Your Wrapped, Anytime", `S`) across This Week / This Month / All Time
- [x] Backend security & speed pass: strict HTTPS CDN allowlist + in-flight size caps (`NetGuard`), raster-only bounded image decoding, atomic lyrics cache, `0700`/`0600` storage permissions, deferred GStreamer pre-warm, play-first queue persistence, covering-index SQLite queries, lazy QML Loaders, opt-in online lookup defaults, and 3-step First-Run Setup Walkthrough

## Milestone 4 — Production Polish, CLI, Shell Plugin & Packaging (`v1.0.0` — Complete)

- [x] Single-instance D-Bus activation (`org.omelody.Control`) and headless CLI control (`omelody open <file|folder>`, `play|pause|toggle|stop|next|prev|status --json`)
- [x] Native Omarchy shell bar plugin (`plugin/dante.omelody` / `~/.config/omarchy/plugins/dante.omelody/`) powered by reactive Quickshell MPRIS — hidden when Omelody is closed and appears automatically on launch with now-playing info, album art popup, and transport controls
- [x] 10,000-track stress benchmark verified in CI (`13 ms` cold Backend load, `7 ms` sorted all-tracks query, `3 ms` live search, `<1 ms` listening stats, ~195 ms full app launch-to-first-paint)
- [x] Arch Linux `packaging/PKGBUILD`, desktop MIME associations (`share/omelody.desktop`), updated CI workflow, EN/DA i18n parity audit, and `v1.0.0` README

---

## Current direction — Desktop first

The sole current focus is the native Linux / Omarchy desktop experience:
reliable playback, library management, Home and discovery, accessibility,
performance, and polish. See [Discover roadmap](discover/ROADMAP.md) for
the desktop initiative and its historical audit.

Omelody Pocket, mobile apps, streaming, and device synchronization are not
active plans. Revisit them only if the project direction changes explicitly.
