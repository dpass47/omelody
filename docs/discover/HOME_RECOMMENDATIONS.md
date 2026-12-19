# Local Home recommendations

`HomeRecommendations::trackIds` accepts a caller-owned `sqlite3*`, a shelf,
a limit and the current Unix time in seconds. It returns track IDs, without
changing the database or opening another connection. The caller resolves IDs,
manages connection/thread ownership and chooses when to refresh. The optional
error is cleared on entry and set on SQL failure; an empty result without an
error is valid. Results are capped at 100; nonpositive limits return no rows.
Home computes these queries on a background worker using a read-only SQLite
snapshot, then removes duplicates across visible sections
in display order. Hidden sections do not consume candidates. Users can refresh
the selection and change section visibility, order, pinning and density. Pinned
sections come first. Continue listening participates at its position; if its
track already appears above, it shows the matching-items message instead.
While recommendations are loading or unavailable, Continue listening remains
actionable whenever a current track exists, independently of the snapshot.
While an existing Home view refreshes, its last successfully applied snapshot
remains visible and actionable with a refresh notice; it can be briefly stale.
If refresh fails, stale shelves are hidden and Retry is offered. A track removed
from the library is handled by the usual playback validation.

* **Favorites:** existing favorites, newest added first; ID breaks ties.
* **Forgotten favorites:** favorites with a known `last_played_at` strictly
  older than 30 days, oldest first. Never-played favorites are excluded.
* **Heavy rotation:** counts history events from the last 30 days, including
  both endpoints, excluding future events. Highest count wins, then most recent
  event, then ID. Every recorded event counts, regardless of outcome or duration.
* **On this day:** recorded history events on the same local month and day in
  the preceding 100 calendar years, newest event first, then track ID. Every
  event counts, not just completions; missing/deleted tracks are excluded.
  February 29 matches only leap years. Local day boundaries use the system time
  zone and account for daylight-saving transitions and skipped civil dates;
  changing the time zone can change the results. At most the requested number of distinct tracks per year
  are considered, so duplicates across years can leave fewer results than
  exist. The 100-year bound avoids unbounded work for corrupt timestamps.
  The timestamp index restricts each of up to 100 queries to one local day,
  but grouping and sorting cost time and temporary storage proportional to
  events on that day; very busy histories can make a refresh expensive.
* **Underplayed:** samples tracks with lifetime `play_count <= 2`, including
  unplayed tracks. Favorites and tracks on other shelves are not excluded.
  Up to eight indexed ID probes per requested result (at most 800), plus two
  indexed boundary lookups, are made; duplicates and ineligible rows are
  discarded. The first probe checks the minimum ID; subsequent probes pick a
  random integer between the minimum and maximum ID and check only the first
  track at or after it. At least two probes per requested track are attempted;
  probing stops early once that minimum and the requested number of distinct
  known artists have both been reached. Otherwise the full budget is used.
  Eligible candidates are shuffled before selection: distinct nonempty
  trimmed, case-folded artist names come first; repeated and unknown artists
  fill remaining slots. The minimum ID is always sampled but is not guaranteed
  to appear or be first. Early stopping reduces work but can miss artists that
  further probes might have found. This is a preference,
  not a guarantee of library-wide diversity. A single-artist or unknown-artist
  library can still fill the shelf. It may return fewer than requested, even
  when eligible tracks exist. Sampling favors tracks following large ID gaps,
  is not uniform, and modulo reduction introduces further bias. Refreshes are
  randomized but can repeat. There is no fallback scan.
* **Daily Mix:** a local track shelf, not a playlist or a generated queue. It
  needs no history or favorites and works offline. A fixed SplitMix64 sequence
  seeded by the UTC calendar day selects up to eight visible tracks from up to
  24 candidates, preferring distinct nonempty artist names (case-folded and
  trimmed), then filling with repeated or unknown artists. Candidate selection
  performs two indexed boundary lookups and at most eight indexed successor
  probes per requested candidate (192 for Home), including the minimum ID as
  the first probe. IDs are unique. Same library, day and request limit yield
  the same order across refreshes and restarts; a new day may coincidentally
  produce the same mix. Library or artist metadata changes can change it.
  Sampling is biased toward IDs following large gaps, is not uniform, and may
  miss tracks or return fewer candidates even when more exist; there is no
  fallback scan. The generated candidate order remains stable, but Home omits
  tracks already displayed in earlier sections, including Continue listening.
  Later sections omit tracks displayed in the mix. Changing section order,
  visibility, pinning, or the current track can therefore change the displayed
  mix without changing its generated order. In a one-track library the first
  visible eligible section displays the track.

## Other Home sections

In addition to the track shelves above, Home provides database-backed sections
computed on the same background read-only snapshot (only when visible):

* **Recently added:** uses first-import `tracks.added_at` (schema 11), with a
  view-only local date filter (All recent additions, Today, This week, This
  month) that resets when Home is recreated. Legacy tracks with unknown import
  dates are excluded. Displays up to six tracks after deduplication.
* **Album shelves:** optional unplayed-album, favorite-album, and
  album-suggestion shelves using exact album title and effective album artist
  (including any schema-16 override). See
  [Home album suggestions](../home-album-suggestions.md) for the suggestion
  shelf rules and caveats.
* **Explore your genres:** optional section showing up to 12 exact stored genre
  tag strings ranked by track count (no delimiter splitting). Selecting a genre
  filters All songs without changing playback or the queue.
* **Listening milestones:** optional private progress summary based on retained
  local play starts and measured listening time (`listened_ms`). Unknown legacy
  durations are never estimated; see [measured listening time](LISTENING_TIME.md).

## Refresh, performance, and tests

Home checks for UTC day, local day, and system time-zone changes once a minute,
including after system resume; an in-flight snapshot from a different day or
time zone is discarded and retried. A failed
refresh retains the last successful shelf, which can therefore be from an
earlier day. Refreshing, displaying, or customizing Home does not modify
playback or the queue; activating a track card uses the normal track playback
action.

Results superseded by library or history changes are discarded, and failed
refreshes leave the last successfully loaded data in place. These are simple
heuristics, not personalized guarantees. History may be
incomplete and the lifetime counter and history may differ. The helper expects
the migrated schema with `favorites`, `tracks.play_count`,
`tracks.last_played_at`, and `play_history`; query errors are reported rather
than silently interpreted as empty data.

The existing history timestamp index can restrict heavy rotation to the time
window, but grouping and ordering still cost work proportional to matching
events and can require temporary storage. Migration 15 adds an index for
favorites ordering by `added_at` and `track_id`; actual plans depend on SQLite.
Forgotten favorites can use the last-played index and favorite
primary key, but actual plans depend on SQLite's planner. Underplayed uses the
`tracks` integer primary key for bounded point/successor probes; its work does
not scale linearly with library size, though individual B-tree lookups and
storage latency still have a cost. These synchronous queries can still block
the caller; Home runs them off the GUI thread.

For a local synthetic timing check, an optimized standalone build queried an
in-memory SQLite table with contiguous IDs, 100 repeating artist names and 60%
eligible rows, requesting 24 tracks 1,000 times. Mean query times were 0.082 ms
for 10,000 rows and 0.087 ms for 100,000 rows, with 24 results on average in
both cases. After adding shuffling and early stopping, the same benchmark
measured 0.028 ms and 0.030 ms respectively, again averaging 24 results.
These warm-cache measurements exclude database loading, track
resolution and Home rendering; sparse IDs, eligibility and disk access can
change both results and latency.

The standalone query test is included in `./bin/test`. To run it manually
(from the repository root, with Qt 6 and SQLite development packages installed):

```sh
c++ -std=c++17 -Wall -Wextra tests/home_recommendations_tests.cpp \
  src/homerecommendations.cpp $(pkg-config --cflags --libs Qt6Core sqlite3) \
  -o ./home_recommendations_tests
./home_recommendations_tests
```

Remove the manually built executable after use, or prefer `./bin/test`.
