# Repair

[Overview](README.md)

2026-12-31 — The Server correction drains close-time and fault rows, flushes accepted data and settles the journal sink before finishing. Facts that arrive after close are recorded once. The [observation writer](../../../game/server/live/observations.rs) and [live server coordination](../../../game/server/live/mod.rs) own these paths.

## Applied changes

Applied for the closed journal scope. The fix and shutdown coordination are in `game/server/live/observations.rs` and `game/server/live/mod.rs` ([writer](../../../game/server/live/observations.rs), [coordination](../../../game/server/live/mod.rs)). The later ordinary 188-case selection recorded the same three cases with writer SHA-256 `77B611612A5981C7D58A3699DD2D2C832FAE3AC8B9EFB3F10D9F0D7F56F389EF` and coordination SHA-256 `31D5E396FE11ED67B73F5051E59734DEC0CE1E1E94889FDD272AF7D94EAEF671`. Exact pre-fix digests and source pins for the original three closure leaves are Unknown.
