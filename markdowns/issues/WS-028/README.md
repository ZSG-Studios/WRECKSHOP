# WS-028 — Bind phase-reader pointers to real event lines

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Phase diagnostics (AS25/AS26)

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The AS24 reader could accept unrelated text at a held request or terminal readback pointer. Numeric row order alone also left the ordinary Movement request pointer without its event check.

## Repair and review

AS25 required original producer, event kind and frame on the referenced lines, and joined the terminal tick, extent and evidence-line identity. AS26 retained those joins. CL39 supplied the counterexamples.

## Verification

CL41 independently confirmed that unrelated request or readback text is refused. The released AS26 diagnostic reader (4C6C027B) passed 31 inert controls, with 12 independent checks. The original held-pair and actual phase capture remained separate under WS-003.

## History

2026-12-28 — AS24 false accepts retained and corrected in AS25. MAIN accepted the AS26 reader scope at 23:16 UTC. Warden recorded the grouped closure at 23:18:41 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
