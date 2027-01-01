# WS-030 — Bind the search terminal to an observed in-range counter

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Phase diagnostics (AS25/AS26)

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

AS24 accepted a search terminal ordinal repeated in the report even when it had no counter in the original sequence. The isolated ordinal 900 passed with the original 119–364 horizon unchanged.

## Repair and review

AS25 required a real in-range ordinal bound to the original frame and exact Bevy/PF1 key. AS26 kept the unique counter join and inclusive 119–364 horizon. Frame lag between the matched counter and the successor remains valid.

## Verification

CL41 independently confirmed the invented and missing ordinal refusals, exact selected-range boundary and matching keys. AS26 (4C6C027B) passed 31 inert controls, with 12 independent checks. Live phase capture remained separate under WS-003.

## History

2026-12-28 — AS24 ordinal counterexample retained. AS25 corrected the join, but its extra cross-stream print-order check was superseded by WS-031. MAIN accepted at 23:16 UTC; grouped closure recorded at 23:18:41 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
