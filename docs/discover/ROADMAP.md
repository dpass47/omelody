# Omelody Discover — audit and engineering roadmap

Status: planning baseline, not an implementation commitment. This document audits
the desktop directive through playlist search against the repository at `bdd47f5`.
The gap analysis below is a historical snapshot, not a live feature checklist:
subsequent work added trustworthy first-seen dates for new imports, measured
listening time, playback outcomes, and an initial Home view. See
`LISTENING_TIME.md` and `PLAYBACK_OUTCOMES.md` for their limitations.
Omelody remains local-first and offline-capable, without accounts, telemetry,
advertising, subscriptions, or mandatory AI. Online features remain explicit
opt-in. The current project focus is exclusively the Linux / Omarchy desktop.
Mobile apps, QR pairing, streaming servers, and device synchronization are not
active plans.

## Existing architecture

- `src/main.cpp` creates the Qt Quick engine, `Theme`, `Translator`, and
  `Backend`; `src/Main.qml` owns navigation and much of the interface.
- `Backend` exposes Qt properties, invokables, and list models, coordinating
  database, scanner, GStreamer audio, queue, MPRIS, artwork, lyrics, and settings.
  `database.cpp` uses SQLite and versioned transactional migrations.
- TagLib scanning is incremental and normally read-only. Scans run on a worker;
  explicit tag saves write files. A filesystem watcher updates sources.
- GStreamer playback supports gapless, crossfade, EQ, ReplayGain, output
  devices, queue and position persistence, and PCM-based visualizers.
- Album artwork has local caching and explicitly enabled online lookup; lyrics
  and metadata matching are optional. Theme and translation updates are live.
- CLI and D-Bus single-instance activation, MPRIS, and a shell plugin already
  exist. These should remain independent of navigation and Discover screens.

## Current Home status

Home is implemented with a current-queue resume card, recent tracks and
date-filtered additions, a UTC daily selection, Rediscover, optional favorites,
rotation, On This Day, genre and album-group shelves, and listening milestones.
Sections can be hidden, reordered and pinned, with density and refresh controls.
Queries run off the UI thread. Existing library groups use title and effective
album artist (including any reviewable schema-16 library-only override; see
[album grouping](../ALBUM_GROUPING.md)), not reliable release/edition
identities.

Home remains a work in progress: use it with a real library and prioritize the
user's feedback; deeper personalization, album identity and separate session
resume are not finished. See the [desktop roadmap](../../ROADMAP.md),
[desktop work plan](../DESKTOP_WORK_PLAN.md), and [handoff](../HANDOFF.md) for
current priorities.

## Historical feature gap analysis (at bdd47f5)

| Area | Existing | Gap / direction |
| --- | --- | --- |
| Design and accessibility | Live Omarchy palette, appearance modes, reduced motion, shared icons, buttons, sliders, track list, cover art | Tokens and UI patterns remain partly inline; audit keyboard focus, contrast, screen readers and responsive behavior before consolidating. See `DESIGN_SYSTEM.md`. |
| Navigation | Five views, search, sidebar playlists and source filters, detail views, persistent playback bar | No dedicated Home, configurable/collapsible/resizable sidebar, folder tree, route history or durable browsing restoration. Preserve existing shortcuts and queue during changes. |
| Home and discovery | Recently played/added, most played, favorites, local statistics and persisted current queue | No dashboard, configurable sections, mixes or recommendation engine. Existing history and timestamps have important limitations below. |
| Albums | Album grid/detail, art, track list, album artist, duration and queue/play actions | Edition-safe album identity, richer metadata, explicit album favorites, disc presentation and related-content suggestions need work. Existing grouping by title and album artist can merge distinct editions. |
| Artists | Artist grid/detail, tracks and albums | No complete local popularity, artist favorites, reliable multi-artist roles, release categories or related artists. Artist and album-artist handling needs an explicit model. |
| Genres and folders | Genre is indexed; sources can filter the library | No dedicated genre browser or nested filesystem browser and associated actions. Multi-value genre normalization needs a conservative policy. |
| Smart playlists | Fixed smart views for recent/most played, additions and duplicates | No saved rules, nested groups, editor, preview, templates or query compiler. See `RECOMMENDATION_ENGINE.md`. |
| Traditional playlists | Create, rename, delete, reorder tracks, bulk add, cover collages, M3U import/export; track multi-select | Folders, descriptions, custom artwork, duplicate playlist, playlist search/sort, bulk removal and undo require verification or development. Database primary key `(playlist_id, track_id)` prevents duplicate track entries, so duplicate detection is not equivalent to allowing duplicates. |
| Metadata | Track inspector and explicit tag editor; title, artist, album artist, album, genre, year, track/disc, duration and audio fields | Ratings, skip counts, composer, BPM, key, bit depth, richer release metadata and other requested fields are not currently represented in `Track`. Treat unavailable data as unknown, never fabricate it. |
| History and resume | Track play count, last-played time, timestamped play history, current queue and one playback position; local stats | No session/playlist context, per-track saved positions, completion or skip events. Existing history records track plays, not measured completion; don't infer listening duration or completion from it. |
| Search | Live SQLite `LIKE` search across track, album and artist fields | No separate discovery search experience or playlist search; measure before changing indexing. |
| Library Doctor | Duplicate-track smart view and missing-artwork/metadata actions | No unified Library Doctor; scope and safe actions need separate product design. |
| Settings and integration | Settings, EN/DA catalogs, shortcuts, CLI, MPRIS and optional YouTube import | Integrate additions without regressing existing controls, translations or opt-in privacy behavior. |

### Historical data integrity findings

1. `tracks.indexed_at` is updated on every reconciliation
   (`src/database.cpp`, upsert), and recent additions sort by that value.
   It is **not** a reliable first-import date. Add a first-seen value that is
   not updated by rescans. Existing databases cannot recover original import
   dates reliably: mark migrated values as approximate/unknown rather than
   presenting them as certain. Test overlapping sources and removal/re-add.
2. Play history contains only track ID and play timestamp. Statistics and
   recommendations cannot honestly claim completion, skips, session context,
   or measured listening time from these records. Add versioned event data
   prospectively, preserving historical records and clearly distinguishing
   unknown from zero.
3. Album APIs identify albums by title and artist, not a durable release ID.
   Don't automatically merge or split editions based on speculative heuristics;
   define conservative identities and migration/ambiguity behavior first.
4. Keep rules and domain data separate from UI state and machine-specific paths
   where practical, without adding synchronization machinery to desktop work.
   Local integer IDs and filesystem paths are not portable identities.

## Original phased implementation proposal

Each phase ships independently, with schema migration tests, offline operation,
EN/DA parity, keyboard and theme coverage, and measured performance. Priorities
are proposed for review, not permission to implement all phases at once.

### 0 — Baseline and decisions

- Establish reproducible startup, navigation, idle and large-library baselines
  (`PERFORMANCE.md`); visually inspect themes, screen sizes and accessibility.
- Agree album identity, first-seen migration semantics, privacy/retention of
  listening events, playlist duplicate policy and portable identity boundaries.
- Capture existing navigation/queue/shortcut regression tests. Split large QML
  and backend responsibilities incrementally only where a feature requires it.

### 1 — Trustworthy library foundation

- Add non-destructive first-seen timestamps with provenance and tests; avoid
  inventing pre-migration dates. Preserve scanner and tag-write behavior.
- Design optional, locally stored playback events: start, meaningful progress,
  completion and skip with clear thresholds, deduplication, retention and
  privacy controls. Keep old history readable and unknown values unknown.
- Establish clear domain contracts and an edition-aware album identity
  approach, with conservative migration and duplicate/ambiguity tests.

### 2 — Design system and navigation

- Extract semantic tokens and reusable components incrementally, respecting live
  theme and reduced motion. Test contrast, focus, selection and disabled states.
- Introduce a route model and Home entry while preserving playback, keyboard
  shortcuts, detail navigation, scroll positions and existing views. Add history
  and restore behavior; sidebar customization follows once behavior is stable.

### 3 — Useful Home, even with no history

- Deliver a small, distinct set: continue current queue, genuinely recently
  added, recently played and diverse library discovery. Make empty/cold states
  useful, and distinguish resume from play anew.
- Add configurable sections, density, ordering, hiding, pinning, refresh and
  defaults; then add rotation, forgotten favorites and mixes only when the
  underlying data supports their claims. Avoid cross-section repetition.

### 4 — Browse and library depth

- Improve album and artist detail with available metadata, disc grouping,
  local-related content and honest unknown states. Add album/artist favorites
  when identity and migrations are settled.
- Add genre browsing and a nested folder browser with safe recursive play,
  shuffle, queue and playlist actions. Preserve metadata-based browsing.

### 5 — Smart playlists

- Implement a versioned, validated rule AST and parameterized SQL compiler,
  bounded nested groups and supported field/operator registry.
- Add sorting, limits, preview, estimated duration, save/duplicate and optional
  templates. Expose only available fields; progressive enhancement for new
  metadata/events. See `RECOMMENDATION_ENGINE.md`.

### 6 — Playlist organization and further personalization

- Add folders, pinned playlists, descriptions, custom art, search/sort, bulk
  removal and duplication; decide duplicate-entry semantics before migration.
- Add recommendations and remaining Home sections incrementally, evaluating
  diversity and quality locally. Undo/redo and Library Doctor require separate
  scoped designs and should not block core playback.

## Validation gates

- No loss of library data, favorites, playlist order, queue, position or
  settings across migrations; test real prior schema versions and rollback.
- No unexpected network requests or source-file changes. Tag writes remain
  explicit; tests use isolated temporary libraries and databases.
- Preserve playback across routes, shortcut behavior, MPRIS/CLI and existing
  theme/i18n functionality. Exercise keyboard, focus, empty, large and narrow
  layouts and reduced motion.
- New queries are parameterized, bounded and tested with malformed rules.
  Measure 10,000+ tracks and larger scenarios without treating historical
  benchmark numbers as current measurements.
