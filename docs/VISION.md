# Omelody product vision

**Make owning a music collection feel better.**

Omelody is a native Linux / Omarchy music player for people who want their own
music to feel easy to explore, beautiful to use and entirely theirs. It should
feel at home on the desktop, start quickly, and let listening take priority
over managing the application.

## Product promises

- **Your music stays yours.** Local-first, no mandatory account or internet,
  advertising, telemetry, subscription, or AI dependency. Online lookups are
  optional and explicitly enabled; media files are not changed during scanning.
- **Listening is the primary job.** Common playback, search, queue and library
  actions are immediate. Advanced features use progressive disclosure.
- **Discovery is honest.** Recommendations use available local data and explain
  why something appears. Unknown history or metadata is never invented.
- **Native and personal.** Respect Omarchy themes, Linux media controls,
  keyboard workflows and the user's chosen layout. Avoid copying other apps.
- **Trust before novelty.** Preserve user files, favorites, playlists, queue
  and settings. Prefer small, reversible changes and evidence over speculative
  redesigns.

## How we choose work

Prioritize in this order:

1. Fix a reproducible issue that threatens playback, data, privacy or basic use.
2. Improve an experience the user actually finds confusing or unpleasant.
3. Add a focused capability that makes an owned collection easier to enjoy.
4. Optimize a measured bottleneck or simplify maintenance.

For each change, state the user benefit, scope and acceptance criteria; keep
the implementation small enough to review; test the affected behavior and
failure cases; then assess the result with the user. Avoid adding a feature
solely because a competitor has it.

## Current focus and boundaries

The desktop application is the product. Home and its local discovery features
are usable but still benefit from real-library feedback, not endless new
sections. Mobile, streaming servers, pairing and device synchronization are
not active plans. The preserved session experiment is not a production design
or a reason to redesign the stable player without a concrete user need.

See the [roadmap](../ROADMAP.md), [handoff](HANDOFF.md), and
[historical project milestones](PROJECT_HISTORY.md).
