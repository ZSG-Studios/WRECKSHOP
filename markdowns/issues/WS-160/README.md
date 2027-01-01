# WS-160 — Keep eligible helpers available when the primary is busy

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Workflow Coordination

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The dispatch planner dropped authorized helper capacity while a qualified primary was busy. It also left the priority of tasks that allow zero helpers unchecked. Test Infrastructure found both gaps.

## Repair and review

Workflow Coordination separated helper-only pickup and asserted the exact primary for zero-helper tasks. It integrated grouped recovery of unsent work and verified numbered publication with the existing missed-dispatch, recovery and restart controls. Manual assignment remained in use during review.

## Verification

The Windows ordinary scheduling run D104-115R passed 109/109, including dispatch restart and duplicate delivery. Terminal `B64A935D`, master `C571E5DC`, selection `AB5A2F55`. Workflow Validation independently verified publication revisions 1–4, envelope `84998150`, attempt `58A0650F`, one actual pickup and release, and matching ledger pins with no re-offer. The live evidence covers one authorized assignment. Restart and replay controls ran as ordinary fixtures.

## History

- 2026-12-29 · Test Infrastructure reported the planner gaps; Coordination corrected routing and recovery.
- 2026-12-30 · Review covered the earlier 108-case inventory. Warden closed on the subsequently verified 109-case result and actual pickup at 16:33 UTC. Exact live resubmission and unattended dispatch were outside the proof.

## Related records

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
