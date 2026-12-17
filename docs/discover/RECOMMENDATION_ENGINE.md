# Local discovery and smart-playlist design

## Recommendation principles

Use local library metadata and explicitly recorded local listening data; no
network, account, model download or mandatory AI. Show the reason for a
recommendation and never invent global popularity, listening duration, rating,
skip or completion data. Unknown is distinct from zero. Recommendations must
remain useful for an empty history, and empty libraries need a helpful state.

Start with simple, explainable candidates: first-seen additions with trustworthy
timestamps, previously played items, favorites, genre/artist diversity and a
refreshable seeded selection. Bound candidate counts and deduplicate across
Home sections. Time-windowed rotation and forgotten favorites require actual
history; completion and skip weighting must wait for prospectively recorded
events. Define ranking, freshness, diversity, caching, exclusions and refresh
semantics with test fixtures before introducing further algorithms.

Persist section preferences locally. A session-resume action must restore the
existing queue and position rather than silently replacing them with a new mix.
Do not present the current single saved queue position as per-album or per-track
resume history.

## Smart rule contract

Represent saved rules as a versioned structured tree, independent of QML and
SQL. Each group has an explicit all/any/exclusion operation and bounded
children; each condition has a registered field, compatible operator and typed
value. Define missing-value, case, date, timezone and relative-date semantics.
Validate on both save and execution; unsupported versions/fields fail visibly
and safely without corrupting saved rules.

Compile using an allowlist of field and operator definitions, never concatenate
user-controlled SQL identifiers or expressions. Bind every value, escape
wildcards where appropriate, enforce depth/size limits, and bound result counts.
Sorting and limits use the same allowlist; random ordering must be measured on
large libraries. Resolve lyrics/artwork availability without implicit network
access. Only expose data fields that exist and whose meaning is reliable.

Tests should cover nested boolean logic, nulls, dates, malicious strings,
unsupported versions, stable sorting, limits, changing library/history,
preview/execution agreement and migration. Cross-device serialization is a
design constraint, not an implemented sync protocol; local paths and database
IDs need explicit portability rules before any future transfer.
