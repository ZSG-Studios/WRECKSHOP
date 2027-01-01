# WS-029 — Reject overlapping records from the same phase stream

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Phase diagnostics (AS25/AS26)

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

AS24 compared adjacent first stamps. It could accept an App update whose start preceded the end of the previous App update. Separate App and Render streams can legitimately overlap.

## Repair and review

AS25 required each same-stream endpoint to be at or before the next start, including Render records. AS26 retained that rule and legal App/Render overlap. CL39 supplied the isolated overlap counterexample.

## Verification

CL41 confirmed same-stream overlap was refused and cross-stream overlap passed. Released AS26 (4C6C027B) passed 31 inert controls and CL41 ran 12 independent checks. This closed the diagnostic reader finding; live phase capture and the functional held pair remained separate under WS-003.

## History

2026-12-28 — AS24 false accept retained. AS25 corrected chronology; AS26 retained it. MAIN accepted the diagnostic scope at 23:16 UTC, and Warden closed the group at 23:18:41 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
