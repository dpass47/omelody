# Desktop feedback work plan

This plan records user feedback and proposed slices, not permission to delete
files, reset metrics, or infer missing metadata. The user wants tested changes
installed automatically, without interrupting active imports. Review each slice
with the user.

## 1. Validate and merge the current fixes

- The user has tested the earlier import progress and found it good; mouse
  scrolling improved somewhat but remained slow on their device.
- Installed for testing: Home refresh stability, initial scrolling and import
  progress, persistent track-list scrollbar, themed scrollbar, list position
  preservation during model refresh, import activity card and in-memory error
  report, and readable context-menu labels.
- Subsequent installed changes add an icon-only sidebar, themed album/artist
  grid scrollbars that appear only on overflow, and context-menu pointer and
  hover feedback.
- Verify real-device mouse speed, sidebar transitions and reduced-motion
  behavior, scrollbar dragging and visibility, a library refresh during
  import, import failure reporting, and context-menu labels/actions in the
  actual theme. Confirm whether further fixes are needed before merging.
- The user approved the desktop feedback fixes for merging. Confirm the
  newly adjusted paused ribbon visually and continue to refine real-device
  scrolling if needed. Do not merge preserved experiments accidentally.

## 2. Album and artist grouping

**Problem:** Missing album-artist tags can split one album into separate cards
for each track artist or featured collaboration. Artist spelling, variants,
featured performers, and special editions can also clutter browsing.

- In review: user-selected, library-only album-artist overrides with preview and
  restore, plus conservative on-demand split suggestions requiring explicit
  approval. These do not automatically deduplicate artist aliases or resolve
  album editions. See [album grouping](ALBUM_GROUPING.md).
- Audit the existing grouping and detail/playback paths; design with concrete
  examples and include missing metadata, featured artists, compilations,
  same-title releases by different artists, and different editions.
- Prefer explicit, reviewable local grouping or metadata corrections over
  silently stripping artist names or merging identical album titles. Preserve
  original track credits and avoid editing audio files without explicit consent.
- Agree on how users can inspect, correct, and undo a grouping. Ensure album
  and artist cards, tracks, search, queue creation and Home agree on identity.
- Add migration, rescan, ambiguity, large-library and interaction tests.
  Album and artist identity is a separate design problem, not a safe automatic
  string replacement.

## 3. Safe track removal

- Design a confirmation dialog with **Also move the audio file to Trash**
  unchecked by default; cover single and multiple selections.
- Library-only removal needs a durable exclusion so rescans do not re-add the
  track. Decide how users can undo or restore exclusions.
- Define and explain consequences for queue entries, playlists, favorites and
  listening history before implementing. Preserve history wherever possible;
  never reset end-user metrics as a shortcut.
- Use a reversible desktop Trash operation, never permanent deletion by
  default. Test partial failures, missing files, overlapping sources and
  rescans; do not silently remove a library entry if its requested file move
  failed.

## 4. Trustworthy listening signals and metadata

- Review and test observed time, starts, skips, seeks, pause/resume, buffering,
  gapless, crossfade, restart and failure paths with isolated fixtures.
- Preserve historical data and unknown legacy durations; test migrations.
  The user permits discussion of resetting their own metrics for testing, but
  requires explicit confirmation and this must never be shipped to end users.
- Assess real-library metadata coverage with consent and without publishing
  private track lists. Document missing/ambiguous signals and conservative
  fallbacks. See [recommendation data](discover/RECOMMENDATION_DATA.md).

## 5. Local algorithmic playlists and Home

- Define a small first mix: explain its inputs and selection rules, handle
  missing tags and no listening history, avoid modifying the queue merely by
  browsing, and work offline without accounts or telemetry.
- Test relevance with the user, consistency, failure paths, and performance on
  large libraries and long histories before adding more mixes.
- Explore an inviting Home hero combining Continue Listening, artwork and a
  mini-player or subtle visualizer; ensure clear play/pause, keyboard access,
  reduced motion, responsive layouts, and no surprise playback.

## 6. Import reporting follow-up

The current report shows up to 200 downloader error lines in memory, until the
next import or app exit. Errors may contain IDs or private links; some failures
may have no useful title. If the user wants persistent history, design retention,
privacy, clear/delete controls and failure limits explicitly before storing it.

## 7. Playback favorites and context actions

- Make it easy to favorite or unfavorite the current track directly from
  playback, considering the bottom player bar and Now Playing pane.
- Provide appropriate right-click context actions for the current track and
  other playback surfaces. Review existing actions first so they remain
  consistent with the library rather than duplicating or mislabeling them.
- Keep favorite state synchronized across playback, the library and Home;
  handle no current track and tracks removed from the library safely.
- Test mouse and keyboard operation, accessible labels, theme contrast, and
  queue and playback preservation.

## 8. Library management and duplicate review

Consider a dedicated Library Management area that brings together split-album
suggestions, duplicate review, and safe removal without crowding normal
listening. Decide its navigation and appearance with the user.

- The existing Duplicates view matches case-insensitive title and artist only.
  It identifies candidates, not necessarily duplicate files or recordings.
  Live versions, remasters, edits, and missing metadata can produce misleading
  matches; never treat the existing filter as permission to remove files.
- Design review groups that explain why tracks match and show useful
  differences such as album, duration, format, bitrate, file size and path.
  Distinguish verified byte-identical files from metadata-only candidates;
  different encodings of the same recording are not necessarily byte-identical.
- Offer a suggested copy to keep with a transparent reason, but allow the user
  to change it. Consider reversible library-only hiding with an undo/restore
  view before any removal. Hidden tracks must not silently reappear on rescan.
- Any bulk hide or removal must show exactly what will happen and require
  explicit approval. Moving audio files to Trash is optional and off by
  default; do not permanently delete them. Handle missing files, partial
  failures, links, overlapping sources and races without silently losing data.
- Define how hidden or removed copies interact with playlists, the active
  queue, favorites and listening history before implementation. Never discard
  end-user metrics or silently combine histories.
- Keep expensive verification opt-in, cancellable, local and off the UI
  thread; measure performance on large libraries and avoid unnecessary reads.
