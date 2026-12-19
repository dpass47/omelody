# Home album suggestions

This optional Home shelf uses exact album navigation identity: album title and
effective album artist (library-only album-artist override when set, otherwise
embedded album artist, then track artist; see
[album grouping corrections](ALBUM_GROUPING.md)). It finds other played album
groups with the same effective artist as a valid group containing a favorite
track. It excludes groups containing favorites and groups where every track has
zero recorded plays. Unknown or blank album and artist labels are excluded.
Matching is case-sensitive and does not infer relationships between different
spellings. Compilation labels such as “Various Artists” are treated literally,
so they can connect unrelated performers.

The query runs only when the shelf is visible, on the Home read-only snapshot
(see [Home recommendations](discover/HOME_RECOMMENDATIONS.md)). It scans tracks
and builds temporary grouping and ordering B-trees; the result limit does not
bound the work. On this machine, an in-memory synthetic SQLite database with
10,000 tracks, 1,000 album groups and 20 favorites returned 24 rows in a median
5.77 ms (11 runs, 5.54–5.96 ms). `EXPLAIN QUERY PLAN` showed two track scans,
primary-key favorite lookups, and temporary B-trees for grouping and ordering.
This is not a disk or large-library benchmark; latency and memory use can grow
with library size and favorite distribution.
