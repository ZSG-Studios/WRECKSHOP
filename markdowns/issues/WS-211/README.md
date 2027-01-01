# WS-211 — Preserve close-time server journal rows

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The Host could lose close-time and fault records even when the journal footer reported a complete result. The old shutdown path left late rows undrained, flushed only selected row kinds and did not wait for the sink when it was dropped.

## Repair and review

The Server repair drains accepted rows, waits for the sink during teardown and records facts written after close once. Networking accepted the source review of the [journal writer](../../../game/server/live/observations.rs) and its shutdown path.

## Verification

Recorded passes covered idle flushing before finish (`EEE3B22A`), writing every accepted row on sink drop (`7BF6D83F`), and recording post-close facts once (`23AB7C38`). These are the original focused result digest prefixes.

## History

2026-12-31 — MAIN confirmed closure after Networking review and the three focused passes.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
