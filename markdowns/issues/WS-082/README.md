# WS-082 — Verify startup retention timing and accounting

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Workflow Tooling and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

ST36 held startup ownership for 109.664 seconds after the completed receipt while retiring ten prior successes. That interval includes the retirement and remaining shutdown work. The time attributable to an individual filesystem operation is Unknown.

## Repair and review

Workflow Tooling separated retention timing from the surrounding receipt-to-release interval and retained exact retirement and mirror accounting. ST48 and ST51 verified the installed timing. MAIN required comparable evidence before closing the earlier one-retirement measurement gap.

## Verification

ST51 recorded a 14.797-second tail with 14.653 seconds measured in retention for one prior run. ST55 retained a 14.977-second receipt-to-terminal interval. C82 observation 15745C5F verified ten retirements, 30 mirrors, zero skips or claims, 75,709 microseconds of fixture timing, and identical last five receipts in all three mirrors. MAIN and Voice independently matched C82 with the original input custody. Warden joined these results under the recorded equivalence decision. ST36 remains historical and provides no measured savings comparison against ST51.

## History

- 2026-12-29 — WD89 kept like-for-like measurement open after ST51.
- 2026-12-30 — C82 original E84C81C4 exited zero, with master 5B224549. Warden closed the retention scope at the 16:52:52 UTC checkoff.
