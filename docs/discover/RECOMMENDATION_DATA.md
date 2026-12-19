# Data available for local mixes

This is a code and existing-test review, not a measurement of any particular
person's library or proof of end-to-end accuracy in every playback mode.
Recommendations must not depend on resetting or rewriting anyone's history.

## Tags and library

The read-only scanner stores title, artist, album, album artist, genre, year,
track and disc numbers, duration, audio quality and artwork when available.
An empty title falls back to the filename; missing artist, album, genre and
album artist remain missing. Album grouping uses album title and effective
album artist (any explicit library-only `album_artist_override` from schema 16,
otherwise embedded album artist, falling back to track artist; see
[album grouping](../ALBUM_GROUPING.md)), so matching names still do not prove
identical editions.
Genre values are treated as exact stored strings, not parsed into multiple tags.
MusicBrainz identifiers, tempo, mood and audio-similarity features are not
currently part of the stored track model. YouTube metadata depends on what the
downloader supplies; embedding metadata does not guarantee album-quality tags.
Do not infer missing facts from titles or filenames.

An isolated tagged-WAV regression test checks scan and database persistence for
album, album artist, genre, year, track and disc numbers, and verifies the scan
does not alter the source. It is not coverage for every file format or tag style.
Unchanged tracks can be reused from the scan cache based on file size and
modification time; external tag changes with both unchanged may be missed.

## Listening signals

Play count means starts, not completed listens. Measured time is conservative
observed playback progress; old unmeasured time remains unknown. Outcomes are
nullable, and a completion or skip has the specific meaning documented in
[playback outcomes](PLAYBACK_OUTCOMES.md). Unknown outcomes are not skips.
Existing automated tests cover progress samples, pause, seeking, restart, gapless
transitions, outcomes and migration preservation. These tests are useful but do
not establish accuracy for all hardware, file formats, buffering or crossfade.
Crossfade measures the active player rather than separately accounting for
overlap; play-start date attribution and the Statistics 2,000-event daily
window also limit how signals should be interpreted. See
[measurement semantics](LISTENING_TIME.md).

## Before implementing mixes

- Test transitions, playback errors and crossfade against controlled audio and
  realistic listening; investigate any discrepancy before weighting outcomes.
- Measure metadata coverage only with the user's consent and avoid exposing
  private track names in public logs or reports.
- Design explainable, bounded local rules with fallbacks for missing tags and
  little or no history. Profile against large libraries and long histories.
- Preserve existing library and metrics on every migration and failure path.
