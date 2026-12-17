# Discover performance and validation baseline

## Existing evidence

The project includes an integrated 10,000-track benchmark in
`tests/omelody_tests.cpp` and an offscreen real-window test. CI builds and runs
the suite in an Arch container (`.github/workflows/test.yml`). README figures
for startup and query times are historical claims, not measurements made in
this audit or guaranteed budgets on every machine.

On the audit machine, `./bin/test` built successfully and CTest reported one
test executable passing in 4.37 seconds. This confirms the current test run,
not individual production performance or comprehensive UI coverage.

## Before feature implementation

Record hardware, software versions, dataset shape, number of sources, cache
state, build type, sample count and measurement method. Capture medians and
tail latency for startup-to-first-paint, library loading, search, route changes,
Home generation and smart-playlist preview at 10k and larger representative
library sizes. Measure idle CPU and memory with playback and visualizers both
inactive and active, and measure scan/rescan separately.

Set budgets after establishing a repeatable baseline. Keep Home and navigation
responsive: avoid blocking the GUI on large queries, deduplicate or cancel stale
requests, bound results and avoid unnecessary refreshes. Profile before adding
indexes, caches or asynchronous complexity. Track regressions alongside
correctness, migration, offline behavior and UI interaction tests.

## Synthetic Home query observations

The supplied synthetic comparison used two library shapes: 10,000 tracks with
200,000 plays, and 100,000 tracks with 2,000,000 plays. In the larger case,
approximately 333,000 plays fell within the heavy-rotation time window. At
100,000 tracks the favorites query median fell from 6.555 ms to 0.008 ms with
the ordering index. Heavy rotation took 463.5 ms at baseline; an experimental
track-first history index reduced it to 40.3 ms, at a reported 32.5 MB extra
storage and additional insert overhead. These are synthetic measurements, not
application latency guarantees; the original hardware, SQLite version, data
distribution, cache state, sample count and exact benchmark harness were not
supplied, so the figures cannot be independently reproduced exactly.

Migration 15 adds only `favorites(added_at DESC, track_id DESC)`. The Home
favorites query orders by those same columns, including the deterministic
track-ID tie break. Do not add the heavier history index on this evidence alone:
test more library and history distributions, storage costs and playback-write
overhead first.

For a repeatable follow-up, record the machine, OS, SQLite version and compile
options, build type, schema and indexes, database pragmas, seed and generation
script. Generate both dataset sizes above, recording favorite counts, timestamp
and play distribution, and window boundaries. Run the actual Home SQL with
identical parameters and limits on separate baseline and indexed database
copies; verify equal results and capture `EXPLAIN QUERY PLAN`. Report warm-cache
and separately defined cold-cache runs, warmups, sample count, median and tail
latency. Measure index creation time and database size with identical page and
journal settings, and time batched history inserts both with and without the
candidate index. Repeat across representative distributions and devices; avoid
comparing measurements taken under different cache or write settings.
