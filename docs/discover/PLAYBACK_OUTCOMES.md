# Playback outcomes

Schema migration 13 adds nullable outcomes to individual play-history records.
Legacy plays, stopped playback, errors, missing files and attempts without
enough evidence remain unclassified. Existing play counts are unchanged.

A natural end, including a gapless transition, is classified as completed only
when observed listening time reaches half the track duration, capped at four
minutes. Unknown duration is unclassified. Seeking to the end alone is not
completion; replayed portions count as observed listening. The measured
duration is conservative and may omit small sampling intervals at boundaries.
Crossfade's existing end-of-stream signal fires slightly before the absolute
end as part of its transition.

Manual Next, switching to a different queue/library item, and switching to a
new collection classify an active playing, paused or buffering attempt as
skipped. Previous skips only when it actually changes tracks; its usual
restart-current-track behavior is a seek, not a skip. Stop and quit do not
count as skips; Next at the end of a non-repeating queue stops rather than skips.
Outcomes are saved locally together with the latest measured
time. A record can be classified only once. Unclassified does not mean skipped.

Outcome data is a foundation for future discovery; this change does not yet
expose skip counts, completion statistics or recommendation rules.
