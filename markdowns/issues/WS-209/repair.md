# Repair

[Overview](README.md)

2026-12-31 — Allow an in-flight exchange to drain and preserve early exit codes. Budget the worst sequence of polling, exchange cutoff, shutdown and error-stream handling. Request restoration shutdown in the first poll so it overlaps the main stop.

## Original failure

The Host waited 500 ms although draining an in-flight exchange and finishing worker shutdown could require 710 ms. Earlier exits during load, cancellation or requested stop also needed to remain observable.

## Applied changes

Applied in `game/runtime/supervisor.rs` (888F9567), `game/server/live/mod.rs` (31D5E396) and `game/server/sessions/stop.rs` (90EB1E3F). The Host changed from a fixed 500 ms wait to `STOP_BOUND.saturating_add(STOP_MARGIN)` with a 200 ms margin. This ties the deadline to the worker shutdown budget and leaves time for polling and final reporting. Preimage digests Unknown. The later live module 6800CD9D retains the expression at lines 64–66 but differs from the reviewed revision.
