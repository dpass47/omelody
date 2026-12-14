# Omelody architecture

## First-slice decisions (2026-10-20)

Omelody is a local-first desktop application. It indexes user-selected folders read-only and never invokes shell commands with media paths. The first slice intentionally supports one persisted library root, a flat track view, and one active playback item. Multiple roots, queues, playlists, and file watching are later migrations rather than implied support.

### Stack review

- **Tauri 2.12 / Svelte 5 / TypeScript** is the desktop shell. The target host has the required WebKitGTK 4.1, GTK3, libsoup3, and app-indicator libraries. It works under Wayland through WebKitGTK/Wry; no compositor-specific logic is used.
- **GStreamer 1.28** is selected after a local capability spike: `playbin3`, `decodebin3`, `autoaudiosink`, and the native `spectrum` analyzer are present and PipeWire/WirePlumber has an active default sink. `playbin3` gives the initial player robust URI decoding and PipeWire output without a shell wrapper. The target host was validated with Rust 1.99.1.
- **Codec availability is a runtime packaging concern.** This machine has the base/good plugins and `gst-libav`, including FLAC, Vorbis, Opus, WAV and FFmpeg-provided formats. `gst-plugins-bad` and `gst-plugins-ugly` are not installed. Distribution packages must depend on GStreamer and document/install suitable plugin sets; Omelody reports playback startup failures instead of pretending a file played.
- **`lofty`** reads embedded metadata in the scan worker. Audio files without usable tags still appear using their filename.
- **`image` 0.25** (MIT/Apache-2.0) decodes a bounded cached cover image only to calculate a small average-color accent; it is never used to decode audio.
- **`notify` 8.2** (CC0-1.0) provides the local recursive source watches. `mpris-server` is MPL-2.0; both are local process dependencies only.
- **SQLite / `rusqlite`** stores only app-owned data in Tauri's application-data directory. The selected `bundled` SQLite feature keeps the development build reproducible; system SQLite packaging can be evaluated later.

All selected Rust crates use permissive licensing: Tauri and its dialog plugin are MIT/Apache-2.0, GStreamer bindings are MIT, Lofty is MIT/Apache-2.0, and rusqlite is MIT. GStreamer itself is LGPL; dynamic system linking is the intended Linux packaging model.

### Boundaries

```text
Svelte UI ── typed invoke contracts ──> Tauri commands
                                        ├── library: walk/read metadata (read-only)
                                        ├── storage: migrations + SQLite repository
                                        └── audio: GStreamer transport and state
```

Rust is the authority for indexed tracks and playback state. The UI never creates an audio element or owns transport state; it only renders command results. The IPC boundary uses explicit serializable Rust response types mirrored by TypeScript interfaces in `src/lib/ipc.ts`. When the command surface grows, generate these contracts (for example with Specta) rather than duplicating a large type surface manually.

Scans run away from UI work and surface per-file read failures as warnings. Audio/library/persistence modules do not import frontend code, leaving room to extract them into workspace crates after the first slice earns that complexity.

### Playback worker and queue (M2)

All GStreamer interaction now lives in one dedicated Rust playback worker. Tauri commands send ordered requests to it, so play/pause/seek/queue changes cannot race a WebView callback or block the UI thread. The worker owns `playbin3`, consumes bus messages for EOS, errors, buffering and duration changes, queries position/duration, and emits a `playback-state` event at most four times per second while active. The frontend subscribes to that snapshot; it never advances a timer or simulates transport state.

The persisted queue is a list of database track IDs plus queue-item IDs. Choosing a row in **All songs** or **Favorites** rebuilds the queue from that ordered collection, beginning at the selected track and wrapping through the remaining tracks; album, artist, and playlist actions likewise build their collection through Rust. Collection replacement is one playback-worker request and one SQLite persistence transaction, rather than one enqueue/persist request per track. The `+` button appends one track. Queue ordering, current item, volume, mute, shuffle, and repeat mode are saved on every mutation. Startup restores the queue and settings **stopped**. Missing indexed files are skipped with a backend message; unavailable queue rows are not played.

Playback events carry transport state but omit the queue payload; the frontend keeps its queue from command responses. This prevents frequent position updates from repeatedly serializing a large collection through Tauri while preserving immediate queue updates after a user mutation.

**Navigation semantics:** previous restarts the current track after three seconds; otherwise it uses the playback history, falling back to the preceding queue item. Repeat `one` restarts on EOS; repeat `all` wraps at queue end; repeat `off` stops there. Shuffle selects only unplayed queue items in its current cycle and resets the cycle only after every item has been used (when repeat-all is enabled). Manual next/previous remains available in every mode.

Keyboard shortcuts: <kbd>Space</kbd> play/pause, <kbd>←</kbd>/<kbd>→</kbd> seek ±5 seconds, <kbd>Ctrl</kbd>+<kbd>←</kbd>/<kbd>→</kbd> previous/next, and <kbd>Ctrl</kbd>+<kbd>M</kbd> mute. They are ignored while typing in inputs or editable elements.

### Initial schema

Migration 1 creates:

| Table | Purpose |
| --- | --- |
| `schema_migrations` | Applied version ledger. |
| `library_roots` | The first selected root (`id = 1`), selection and scan times. |
| `tracks` | App index: canonical path, metadata display fields, duration, size, modification timestamp, and index time. |

Paths are unique. The M1 rescan replaces the index atomically only after discovery has completed; source files are never written. Future migrations should add source IDs before adding multiple roots, then queue/play history/playlists as separate relational tables.

Migration 2 adds `queue_items` (ordered track references) and `playback_settings` (current queue item and transport preferences). The scanner now upserts by canonical path rather than recreating the `tracks` table, preserving stable track IDs used by the queue across rescans.

### Library discovery foundation (M3, partial)

Migration 3 adds case-insensitive indexes for title, artist, and album lookups. SQLite now exposes grouped album and artist projections plus bounded library-wide metadata search; these are direct indexed queries rather than a frontend-filtered copy of the library. Albums and artists remain derived from the stable `tracks` table, so invoking an album/artist play action uses existing stable track IDs and the Rust queue.

The current M3 slice intentionally does **not** claim artwork extraction. Multi-root source ownership is implemented by migration 4; each source is reconciled independently, and overlapping canonical paths map to one stable track record.

### Local-only direction and source roots (M3B)

Omelody has no Jellyfin, remote-streaming, account, or server-sync roadmap. A user can select the same local folders for Omelody and any other library tool, but Omelody only reads its chosen files and maintains its own database.

Migration 4 introduces `library_sources` and `source_tracks`. A completed scan upserts tracks by canonical path, replaces only that source's membership, and removes a track only when no configured source still owns it. Removing a source deletes only Omelody's membership records and orphaned index entries; it never changes media files.

### Incremental rescanning and filesystem watching (M2 completion)

The scanner uses canonical path, byte size, and nanosecond modification timestamp as a metadata cache key. During a rescan, unchanged files reuse their last indexed metadata and duration; only new or changed files are opened by Lofty. A source membership reconciliation still follows every scan, so deletions and overlapping roots remain correct. Files without a usable modification timestamp are conservatively reread.

`notify` owns one recursive Linux watcher per configured source in a dedicated Rust thread. Create, modify, rename, and remove notifications are collected for 900 ms before one source rescan is performed; access-only notifications are ignored. The watcher dynamically replaces its root set when a source is added or removed, emits `library-changed` only after a successful SQLite reconciliation, and the UI refreshes its derived library views from that event. Watch errors and fatal automatic-rescan failures are logged and leave the prior index intact. The watcher never writes, moves, or renames media files.

### Favorites and playlists (M2 follow-up)

Migration 5 adds `favorites`, `playlists`, and ordered `playlist_tracks`, all referencing stable track IDs. Rust commands create playlists, add/remove/reorder tracks, list their tracks, and toggle favorites. Favorites and a playlist editor are exposed in the navigation UI. Playlist playback is assembled by Rust into the existing persistent queue, not by a browser audio element. Watcher-based incremental updates remain a separate follow-up slice.

### MPRIS and media keys (M2 follow-up)

Omelody publishes a local `org.omelody.Omelody` MPRIS service on the session D-Bus using `mpris-server` (MPL-2.0). It mirrors, rather than owns, playback state: MPRIS control methods are forwarded to the existing serialized Rust playback controller, while a local service loop publishes the worker's playback state, volume, shuffle/repeat settings, position, and indexed title/artist/album metadata. Desktop media keys and compatible bars/controllers therefore operate the same Rust-owned GStreamer player as the application UI. No cover-art URL is advertised until the local artwork-cache slice exists.

### Embedded artwork cache and accents (M3)

Migration 6 adds `tracks.artwork_path` and invalidates prior scan fingerprints once so existing libraries extract artwork on their next scan; migration 7 adds `tracks.artwork_accent`. When Lofty reads changed/new media, Omelody selects embedded front-cover artwork (falling back to the first embedded picture), accepts known browser-safe image MIME types, rejects empty or over-20 MiB payloads, and writes the bytes only to an app-data `artwork/` cache. Cache filenames are SHA-256 content hashes, so shared embedded images are stored once and source media is never modified.

Artwork decoding is bounded to 64 MiB of decoder allocation and reduced to a 32×32 thumbnail before calculating the stored RGB accent. Unreadable/unsupported images simply have no art or accent; they never prevent a track from being indexed. The Tauri asset protocol is scoped exclusively to `$APPDATA/artwork/**`; the UI uses it for album cards and now-playing art, with a non-image fallback. MPRIS advertises the same app-owned cover as a `file:` artwork URL.

Local sidecar artwork named `cover`, `folder`, `front`, or `album` with a `.jpg`, `.jpeg`, `.png`, or `.gif` extension is a read-only fallback after embedded artwork. The Settings view also exposes an explicit **Fetch missing artwork** action. Only that action sends the missing album title and artist to Apple’s public iTunes Search API; scans, watches, startup, and playback never make network requests. Exact artist-and-album matches are downloaded at most once per album in a run (up to 100 albums), rate-limited, content-addressed in the same app-owned cache, and persisted in SQLite for offline use on later launches. Missing/ambiguous/unsupported results keep the visual fallback.

On Omarchy, Omelody reads—but never modifies—the documented active-theme state file (`$XDG_STATE_HOME/omarchy/current/theme/colors.toml`, or its standard XDG fallback). A validated hex `accent` updates controls, focus styling, the wordmark, empty-library record center, album/track fallback art, and the restrained shell background glow; foreground text is selected from contrast against that accent. On other desktops or when no state is present, Omelody retains its built-in gold accent.

### Audio analysis and spectrum (M3, first vertical slice)

Do **not** use Web Audio to inspect native GStreamer output. `playbin3` remains Omelody's only decoder and output engine. Its `audio-filter` normalizes decoded output to interleaved S16LE stereo at 44.1 kHz and passes it through GStreamer's native `spectrum` analyzer before it reaches the configured audio sink.

The native analyzer performs FFT work in the media pipeline and posts one 64-band decibel message every 50 ms only while the Visualizer view is active. Rust converts this small message to normalized values, smooths it, and emits `audio-analysis`; no raw PCM is copied into a Rust channel or serialized through Tauri. The spectral trace is an interpolated representation of the FFT bands, not a claim to be a raw PCM waveform.

The Svelte UI receives snapshots independently of rendering. One retained WebGL2 shader/buffer renderer draws both 64 spectrum bars and waveform traces, scheduling at most one render for each analysis update or canvas resize rather than continuously redrawing. WebGL2 is selected as the deployed WebKitGTK baseline; WebGPU is not assumed.

Each analysis snapshot also carries a fixed 128-point spectral contour derived from the same FFT bands. The visualizer owns the event subscription only while its view is mounted, and renders spectrum bars plus an 18-snapshot spectral memory in one WebGL2 canvas. Rendering is scheduled once per received snapshot or resize—there is no animation loop. This produces a short history without recording media or retaining raw PCM.

Analysis is disabled by default and enabled only while the Visualizer view is selected; GStreamer stops posting spectrum messages when disabled. When active, analysis is capped in the native pipeline at 20 frames per second. The WebGL renderer rejects malformed payload lengths and reports context loss without affecting playback. Transport seeks/tracks reset analysis snapshots to silence. Raw PCM oscilloscope recording, preset persistence, shader presets, adaptive themes, and fullscreen controls remain later M3 slices.

## UI direction

The visual language is near-black graphite panels, warm parchment text, and a restrained gold signal color. It is dense enough for a collection while preserving a generous empty state and a persistent transport bar. Keyboard focus rings, semantic buttons/table roles, clear scan states, useful errors, and `prefers-reduced-motion` are included from the first slice. The layout reduces to a focused mobile-width view without assuming an Omarchy compositor or a fixed screen size.

## Milestones

1. **M0/M1 — first audible track:** this slice: native window, read-only folder scan, metadata, SQLite index, selection, GStreamer play/pause, tests and build notes.
2. **M2 — daily listening:** persistent queue, seek/volume/mute, repeat/shuffle, automatic advancement, keyboard transport, favorites, editable playlists, MPRIS/media keys, incremental metadata reuse, and filesystem watching are complete.
3. **M3 — identity:** album/artist discovery, indexed search, embedded artwork cache, album-art color accents, bounded real PCM FFT analysis, WebGL2 Spectrum, and short waveform history are complete; themes, presets, fullscreen shaders, and mini-player remain.
4. **M4 — advanced local audio:** lyrics, ReplayGain, output selection, and documented gapless/crossfade choices.
5. **M5 — device work:** portable sync is previewable, resumable, and non-destructive. Remote media services are out of scope.
