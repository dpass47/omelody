# AGENTS.md — Omelody

## Identity and mission

**Omelody** is a polished, offline-first Linux music player, inspired by the Omarchy aesthetic but usable on other Linux desktops.

Tagline: **Your music. Your library. Your way.**

Build a maintainable open-source application, not a disposable prototype. Prioritize real functionality, responsiveness, musical enjoyment, visual polish, and user ownership of data.

## Environment and proposed stack

- Initial target: Arch Linux / Omarchy, Hyprland on Wayland.
- Backend: Rust, with clear modules for audio, library, persistence, metadata, integrations, and diagnostics.
- Desktop shell: Tauri 2.
- Frontend: Svelte + TypeScript.
- Persistence: SQLite with versioned migrations.
- Metadata: evaluate `lofty`.
- Filesystem watching: evaluate `notify`.
- Playback: evaluate GStreamer and its Rust bindings with a small playback spike before committing to the backend.
- Audio visualization: determine a reliable way to expose PCM/FFT analysis to the frontend without disrupting playback; do not assume Web Audio API can analyze native GStreamer playback automatically.
- Integration: no remote media service is in scope. Users may point Omelody at folders also indexed by other local tools.

Validate current dependency versions, licenses, build prerequisites, and Wayland behavior before implementation. Do not blindly use obsolete API examples.

## Omarchy Development Environment & Dependency Policy

This project is developed on Omarchy (Arch Linux, Hyprland/Wayland).

Before installing tools or dependencies, inspect the existing environment and use any available Omarchy-specific skills or documented conventions.

### Runtime management

- Prefer mise for project-specific development runtime versions.
- Use a project-level mise.toml where appropriate.
- Do not modify global mise configuration without explicit approval.
- Do not install duplicate Node.js, Python, or Rust toolchains unnecessarily.
- Respect existing project toolchain configuration.

### Dependency isolation

- JavaScript: use npm with the existing package.json and lockfile.
- Rust: use Cargo and Cargo.lock.
- Python: if required, use a project-local .venv managed through mise or uv.
- Never install Python packages globally or with sudo pip.
- Do not use pip's --break-system-packages option.
- Do not install tools globally through npm unless explicitly approved.
- Add generated environments and caches to .gitignore.

### System safety

- Do not run sudo, pacman, yay, or other system package installation commands without approval.
- Do not modify global shell configuration, PATH, system services, or Omarchy configuration without approval.
- Prefer existing system libraries over duplicate installations.
- Do not modify unrelated projects or home-directory configuration.
- Do not run broad cleanup commands against shared caches or directories.

### Agent behavior

Before adding a dependency:

1. Determine whether it is actually necessary.
2. Check whether it is already available.
3. Choose the least invasive installation method.
4. Keep project dependencies isolated where possible.
5. Explain any system-level changes before requesting approval.

When working in Git worktrees, remember that worktrees isolate source files but may share system runtimes, user caches, and package manager state.

At the end of each development session, report any newly installed dependencies and where they were installed.

## Product principles

1. Offline-first: local playback never requires an account or network access.
2. Non-destructive: never modify, move, rename, or delete source media without explicit permission.
3. Single source of truth: Rust owns playback and library state; the UI subscribes to updates.
4. Responsive: scanning, metadata reads, and waveform analysis must not block UI interaction.
5. Modular: the music library and playback engine must not depend on the desktop frontend.
6. Local control: avoid telemetry, unnecessary cloud dependencies, and vendor lock-in.
7. Accessible: keyboard navigation, readable contrast, reduced-motion support, and clear status/error messages.
8. Portable future: preserve a path to device syncing and a separate handheld UI without prematurely implementing either.
9. Linux-first, not Omarchy-exclusive: avoid hardcoded home directories or compositor assumptions.
10. Incremental delivery: finish and verify small working vertical slices.

## Feature roadmap

### Phase 1 — Working player
- Launchable native Linux desktop window.
- Dark, attractive app shell with sidebar, library view, now-playing area, and bottom playback controls.
- Add one or more local music folders via a native folder picker.
- Index supported audio files and read embedded metadata and album art.
- Browse/search tracks, albums, and artists.
- Real play, pause, seek, next/previous, volume, shuffle, and repeat.
- Persist sources, library index, settings, and playback queue.
- Handle missing files, permission errors, and unsupported codecs gracefully.

### Phase 2 — Library management
- Editable playlists, favorites, ratings, play history, recent plays.
- Fast search, filtering, sorting, metadata inspection, optional tag editing.
- Incremental scanning and filesystem watching; duplicate detection.
- MPRIS integration, media keys, keyboard shortcuts, and desktop notifications.

### Phase 3 — Visual identity
- [Completed M3 slice] Spectrum visualizer driven by actual decoded PCM: a bounded, leaky GStreamer analysis branch sends compact Rust FFT snapshots to a WebGL2 canvas without affecting playback.
- Waveform visualizers and audio-reactive ambient effects.
- Later: shader-based psychedelic/MilkDrop-inspired modes.
- Album-art-derived accents, customizable themes, compact mini-player, fullscreen visualizer.
- Visualizers must remain smooth and must not compromise audio reliability.

### Phase 4 — Advanced playback and lyrics
- Embedded and sidecar LRC lyrics, synchronized lyric display.
- Gapless playback, ReplayGain, optional crossfade, equalizer, audio output selection.
- Document tradeoffs where features conflict (e.g. crossfade vs gapless).

### Phase 5 — Omelody Pocket
- Device profiles, selected-playlist syncing, copy/transcode, manifests, offline playback.
- Future custom portable hardware with USB-C and tactile controls.
- Device syncing must be safe, previewable, resumable, and non-destructive by default.

## Architecture

Prefer a Rust workspace or comparably clean module boundaries:
- `audio`: playback engine, queue, output, transport, playback events.
- `library`: filesystem discovery, indexing, scanning, deduplication.
- `metadata`: tags, artwork, lyric discovery.
- `storage`: SQLite access, migrations, settings.
- `integrations`: future local desktop services only; no remote media-service integration is planned.
- `analysis`: future PCM/FFT/waveform extraction.
- `ui`: Tauri/Svelte desktop application.

These are logical boundaries, not a demand for seven crates on day one. Choose the smallest sensible implementation.

Use typed Rust–TypeScript IPC. Avoid UI-owned playback state, synchronous full-library scans, and brittle shell-command wrappers. Never pass untrusted file paths into shell strings.

## UI direction

- Dark-first, elegant, minimal, expressive.
- Album art as a centerpiece; restrained ambient glow and subtle motion.
- Dense enough for serious music-library browsing, without feeling cluttered.
- Inspired by classic Winamp's personality and modern desktop polish; do not copy branding or proprietary artwork.
- Test on a 3440×1440 ultrawide and standard laptop/desktop window sizes.
- Design a cohesive visual system: spacing, typography, focus states, controls, panels, and empty states.

## Development rules for agents

1. Inspect existing code, docs, and recent changes before editing.
2. For major work, briefly describe the plan, assumptions, and affected modules.
3. Implement the smallest coherent, working vertical slice.
4. Use real playback, real scanning, and real state; never claim mocked features are complete.
5. Run formatting, linting, compilation, and relevant tests. Report commands and actual outcomes.
6. Never silently delete features or disable tests to get a build passing.
7. Do not modify source music files during scans or playback.
8. Include error handling, cancellation/recovery, and useful logging for long-running tasks.
9. Use migrations for schema changes; preserve user data.
10. Update documentation and the roadmap after completing a milestone.
11. Commit logical, verified milestones when appropriate; never rewrite user history without permission.
12. Ask before major stack changes, destructive operations, new online services, telemetry, or paid dependencies.

## Initial acceptance criteria

A user on Omarchy can launch Omelody, choose a local music directory, see real discovered tracks, select one, and hear it play with functioning play/pause controls. The app displays errors rather than silently failing, and the repository includes reproducible build instructions and tests.

Do not claim other roadmap features are implemented until they work.
