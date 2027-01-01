# WS-031 — Accept valid cross-stream terminal and counter order

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Phase diagnostics (AS26)

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

AS25 rejected an App terminal printed before the Render counter it referenced. The Render stream can publish the ordinal before logging it, so the App can observe it and log first.

## Repair and review

AS26 removed the cross-stream stdout line-order dependency. It retained strict same-stream chronology and required the same original in-range ordinal, exact frame key and full horizon.

## Verification

CL41 tested the terminal-first interleaving independently, binding ordinal 360 to Bevy/PF1 364. Removing that counter still refused. All 31 inert AS26 controls passed at 4C6C027B, with 12 independent checks. The diagnostic reader closure carried no live phase or held-pair credit.

## History

2026-12-28 — CL40 retained the AS25 false refusal. AS26 corrected it. MAIN accepted the reader scope at 23:16 UTC; Warden recorded closure at 23:18:41 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
