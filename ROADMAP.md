# Omelody Desktop Roadmap

Omelody is a native, offline-first music player for people who love owning
their music. The goal is to make a personal collection feel welcoming,
effortless and rewarding—without accounts, advertising, telemetry, mandatory
internet, or subscription requirements.

This is a prioritized direction, not authorization to implement every item.
Choose the next slice with the user, keep it small, and ship it only after
review and testing. See [product vision](docs/VISION.md),
[handoff](docs/HANDOFF.md), and [project history](docs/PROJECT_HISTORY.md).

## 1. Validate and refine the desktop experience

**Outcome:** Omelody feels dependable and intuitive with a real music library.

- Use the current `main` with the user; gather concrete feedback on Home,
  playback, library navigation, playlists, settings, and visual polish.
- Reproduce and prioritize real problems. Exercise playback, queue edits,
  pause/resume, restart and source removal before proposing large rewrites.
- Fix high-impact issues in focused increments, preserving music files,
  library data, queue and playback on failure.
- Check keyboard, theme contrast, narrow layouts, accessibility and EN/DA
  translations for affected flows.

**Done when:** the user has reviewed the real experience, the agreed
high-priority issues are fixed and tested, and remaining issues are recorded.
The review should verify that restart restores the current queue and position,
and missing files have a clear, recoverable outcome. Don't treat unverified
scenarios as confirmed defects.

## 2. Make the library and discovery more rewarding

**Outcome:** users can find, understand and enjoy their collection without
extra clutter or invented claims.

- Refine existing Home sections and recommendations based on feedback; keep
  them local, explainable and useful for a library without listening history.
- Improve album/artist browsing and edition handling where the data supports
  it. Existing title/artist album groups are not reliable edition identities.
- Consider rule-based smart playlists and playlist organization as separate,
  scoped projects after the user's priorities are clear.

**Done when:** agreed improvements work offline, explain their inputs, respect
the queue and user files, and pass migration, interaction and performance tests.
A user should be able to find and play an album, edit the queue, and return to
Home with a keyboard, with visible focus and legible light/dark contrast.

## 3. Release confidence and maintenance

**Outcome:** the desktop app is straightforward to build, test and ship.

- Measure startup, Home refresh, long listening histories, idle usage and large
  libraries with reproducible workloads; fix measured bottlenecks.
- Review public screenshots for privacy and artwork/lyrics rights; verify
  visualizer/icon provenance and any required notices.
- Before a package release, replace the PKGBUILD `SKIP` checksum with a
  verified release checksum and review CI/packaging reproducibility.
- Keep documentation, EN/DA catalogs and release/version claims current.

**Done when:** release checks and provenance are documented, package sources are
verified, and supported workflows pass on the target desktop.

## Outside the current scope

Mobile apps, QR pairing, streaming servers, device synchronization and the
unreviewed session-identity experiment are not active work. No work on them
should be assumed from this roadmap. The preserved experiment is described in
the [handoff](docs/HANDOFF.md) and must not be merged as-is.
