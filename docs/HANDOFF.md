# Omelody desktop handoff

This is a stopping-point guide for the next contributor or agent, not a request
to begin a particular feature without the user's input. Start with the
[product vision](VISION.md) and [prioritized roadmap](../ROADMAP.md).

## Direction

Focus exclusively on the native Linux / Omarchy desktop music player: make the
existing product feel reliable, fast, private and pleasant to use. Mobile apps,
streaming servers, pairing and device synchronization are not active plans.
Don't introduce synchronization infrastructure as a requirement for desktop
features. Offline operation, user-owned files, opt-in online lookups and
backward-compatible migrations remain important.

## Current state

- Work in progress is stacked on `fix/track-context-menu`, not merged
  into `main`: Home keeps its last applied shelves during loading, discrete
  mouse-wheel travel is increased, and YouTube imports show the current item
  and total when known. Those earlier changes were installed; the user reported
  that import functions looked good and scrolling improved somewhat.
  Later changes add a themed scrollbar, preserve the visible track across model
  refresh, polish import activity, show an in-memory downloader failure report,
  and fix unreadable context menu labels. They have not yet been installed.
  The user's large import was running when this work began; do not restart the
  player or disturb it without checking first.
- The user explicitly requires preserving end-user listening metrics. Do not
  reset their personal history without confirmation; prefer isolated fixtures.
  See [recommendation data](discover/RECOMMENDATION_DATA.md) for data limits.
- `main` contains the Home dashboard and reliability improvements through the
  desktop-focus documentation update. The source version is 1.0.1; it is not a
  claim that all current commits are in the v1.0.1 release.
- Home provides current-queue resume, recent plays and additions, a daily local
  selection, Rediscover, and optional favorites, rotation, On This Day,
  milestones, exact-tag genres and album-group shelves. Sections can be
  customized. See [Home recommendations](discover/HOME_RECOMMENDATIONS.md).
- Queue resume is for the current active queue and position, **not** separate
  saved album or playlist sessions. Album grouping uses title and effective
  artist; it does not reliably distinguish editions. Legacy import dates and
  legacy listening durations are unknown, not invented.
- The local `feat/session-snapshot-foundation` branch, commit `45fd297`, is a
  **preserved, unreviewed experiment: do not merge or install it**. Its own
  warning file describes unresolved identity and playback-transition risks.
  It is local only, not on the remote. The user chose to preserve it for
  reference while returning to the desktop product; do not resume or discard
  it without discussing the approach.

## Recommended next work

The current user-feedback priorities and validation checklist are in
[desktop work plan](DESKTOP_WORK_PLAN.md).

1. Start with a hands-on review of `main` with the user and their library.
   Ask what feels awkward or missing in Home and the desktop experience;
   prioritize real, reproducible problems over speculative infrastructure.
2. Review normal playback workflows (play an album, queue edits, pause/resume,
   restart and source removal) and fix confirmed issues in small, independently
   reviewed changes. Preserve queue, history and user files on failure.
3. Use the repository audit findings as a backlog: review public screenshots
   for privacy and artwork/lyrics rights, verify provenance and required
   notices for visualizer ports/icons, and replace the PKGBUILD's `SKIP`
   checksum with a verified checksum when preparing a release. Do not remove
   site assets or `docs/CNAME` without user approval.
4. Profile the actual UX before optimizing. `discover/PERFORMANCE.md` records
   synthetic measurements and caveats; heavy rotation with long histories is
   a watchpoint. Full startup, cold-cache and accessibility measurements remain
   outstanding.

## Build, tests and Git

Repository: `/home/dante/Work/omelody`. Check `git status --short --branch`
before changes; don't reset or discard unfamiliar work. Use focused branches,
review diffs, test, and merge only when appropriate. A separate
`feat/youtube-playlist-import` worktree and `archive/tauri-prototype` branch
exist and should not be removed without asking.

```sh
./bin/build
./bin/test
cmake --install build --prefix ~/.local
```

`bin/test` builds and runs both CTest executables, including the offscreen Qt
tests and 10,000-track benchmark. The installed binary can lag behind the
checkout; rebuild and install only when the user wants to use that version,
then restart any running Omelody instance. `build/` is ignored.

The product page is under `docs/` and published with GitHub Pages. Keep
`docs/CNAME` for the configured custom domain. See [website guide](WEBSITE.md).
