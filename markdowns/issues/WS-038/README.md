# WS-038 — Allow disjoint routine jobs to proceed

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Voice

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

A blanket slot-count hold delayed compatible routine jobs even when their inputs and output roots were disjoint. An initial lifecycle attempt encountered a junction denial.

## Repair and review

Voice removed the blanket count restriction from the launcher and policy, retained real shared-input ownership and the dedicated performance quiet window, and corrected two stale skill phrases. Tooling independently reviewed the lifecycle. The installed count-removal pins were `9581E77D` and `E2480B98`.

## Verification

The Windows lifecycle exited zero over nine groups. During the measured 30.5906134-second concurrent interval, the isolated candidate and the original functional launcher used distinct roots. Actual ownership conflicts still excluded overlapping edits. TC9 supplied independent review. Dedicated performance execution was outside this proof.

## History

2026-12-29 00:49:17 UTC: Warden closed the policy and launcher scope. The junction denial and the 239.30-second repair miss remain historical evidence.
