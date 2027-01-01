# WS-220 — Confirmed backlog stalled the client stream

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Networking

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A backlog above 256 pending records failed the stream before the client drained confirmed records. The audit estimated that a healthy client could freeze after a stall of about 4.3 seconds. That trigger was inferred from source.

## Repair and review

Networking changed the client to drain confirmed records across the buffer limit and fail only when the over-limit records could not be confirmed. Client accepted the wave 1 source change.

## Verification

The paired cases `confirmed-backlog-beyond-the-buffer-is-delivered` and `unconfirmed-backlog-beyond-the-buffer-fails-the-stream` passed in the G4 repeat, 8/8 in verification `071E092D-A2A8-4F16-82DD-F63E1269B7D1`. Recorded input pins matched.

## History

- 2026-12-31 — The Warden recorded closure after the repeat. The stall duration remained a source-derived estimate.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
