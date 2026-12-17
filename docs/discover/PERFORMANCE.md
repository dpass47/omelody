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
