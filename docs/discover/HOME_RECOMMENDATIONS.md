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
the selection and change section visibility, order, pinning and density.

* **Favorites:** existing favorites, newest added first; ID breaks ties.
* **Forgotten favorites:** favorites with a known `last_played_at` strictly
  older than 30 days, oldest first. Never-played favorites are excluded.
* **Heavy rotation:** counts history events from the last 30 days, including
  both endpoints, excluding future events. Highest count wins, then most recent
  event, then ID. Every recorded event counts, regardless of outcome or duration.
* **Underplayed:** samples tracks with lifetime `play_count <= 2`, including
  unplayed tracks. Favorites and tracks on other shelves are not excluded.
  Up to eight indexed ID probes per requested result (at most 800), plus two
  indexed boundary lookups, are made; duplicates and ineligible rows are
  discarded. It may return fewer than requested, even when eligible tracks
  exist. Each probe picks a random integer between the minimum and maximum ID
  and checks only the first track at or after it. This favors tracks following
  large ID gaps, makes the minimum ID unlikely in sparse libraries, and is not
  a uniform sample of tracks; modulo reduction introduces further slight bias.
  There is no fallback scan.

Results superseded by library or history changes are discarded, and failed
refreshes leave the last successfully loaded data in place. These are simple
heuristics, not personalized guarantees. History may be
incomplete and the lifetime counter and history may differ. The helper expects
the migrated schema with `favorites`, `tracks.play_count`,
`tracks.last_played_at`, and `play_history`; query errors are reported rather
than silently interpreted as empty data.

The existing history timestamp index can restrict heavy rotation to the time
window, but grouping and ordering still cost work proportional to matching
events and can require temporary storage. Favorites ordering by `added_at` has
no dedicated index in the existing schema and may sort all favorites despite
the limit. Forgotten favorites can use the last-played index and favorite
primary key, but actual plans depend on SQLite's planner. Underplayed uses the
`tracks` integer primary key for bounded point/successor probes; its work does
not scale linearly with library size, though individual B-tree lookups and
storage latency still have a cost. These synchronous queries can still block
the caller; in particular, run heavy rotation and favorites off the GUI thread
for large collections. No schema or index changes are made here.

The standalone query test is included in `./bin/test`. To run it manually
(from the repository root, with Qt 6 and SQLite development packages installed):

```sh
c++ -std=c++17 -Wall -Wextra tests/home_recommendations_tests.cpp \
  src/homerecommendations.cpp $(pkg-config --cflags --libs Qt6Core sqlite3) \
  -o /tmp/opencode/home_recommendations_tests
/tmp/opencode/home_recommendations_tests
```
