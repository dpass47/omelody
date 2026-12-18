# Measured listening time

## Storage and compatibility

Schema migration 12 adds nullable `play_history.listened_ms`. NULL means
unmeasured, including all pre-migration records. New playback attempts have a
measured record starting at zero. Play counts still count starts, not completion.
Schema 13 separately adds nullable playback outcomes; see
[playback outcomes](PLAYBACK_OUTCOMES.md).

Each playback attempt has its own history ID, including repeats, gapless
transitions and restarting a saved queue. A restored position is never credited
as listening. Existing favorites, playlists, history and settings are preserved.

Checkpoints write the absolute accumulated milliseconds, never increments.
Duplicate or stale checkpoints cannot inflate or reduce recorded time. Updates
target the history ID and never turn an unknown legacy value into measured time.
This is local data, with no networking or source-file writes.

## Measurement

The existing GStreamer position poll (250 ms) observes forward media progress.
Each sample is capped by monotonic elapsed time; backwards or implausibly large
position jumps are discarded. Explicit seeks, playback-state changes, new files,
gapless transitions and pipeline reconfiguration reset the sampling baseline.
No new idle polling timer is introduced.

This measures observed playback, not whether a person heard the audio: muting
does not stop the counter. Stalled positions and buffering do not accrue time.
Replay after a backwards seek counts again only as it actually progresses.

This is conservative sampled measurement, not sample-exact audio accounting.
Initial and final partial sampling intervals can be omitted, including at
pause/seek/track boundaries. It does not estimate missing intervals using a
track's declared duration. Crossfade follows the active playbin track; it does
not independently credit overlapping audio.

## Persistence and statistics

Backend uses the existing five-second persistence timer, and flushes observed
progress on non-playing status, new playback attempts, opening Statistics, and
normal shutdown. A crash may lose progress since the last successful checkpoint;
downtime is never added on restart. Database write errors are surfaced through
the existing error channel.

Summary, track, artist and album time totals sum measured milliseconds, then
convert to seconds. Daily time bars also use measured data. Unknown historical
time contributes no seconds; its plays remain visible, with an explanatory
notice in Statistics.

Existing history range/day attribution remains based on the play's start time,
not a split of progress across midnight. Daily activity retains the existing
2,000-event window. Full event/session modeling, time-boundary splitting,
exposing outcomes in statistics, and retention controls remain possible desktop work.

## Regression coverage

- Deterministic progress samples: stalls, backwards/forwards discontinuities,
  baseline resets, jitter bounds and restored positions.
- Schema-11 migration, unknown legacy time, idempotent/stale checkpoints,
  persistence across reopen and consistent measured totals.
- Real WAV playback through a synchronized fake sink: periodic persistence,
  pauses, forward/backward seeks, track switching, shutdown and restart.
- Real gapless transition: time assigned to each track's history record.
