# WS-027 — Reservation selector omitted workflow assignments

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Warden; independent Workflow Coordination

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The changed-only selector focused on Stage 1 rows and omitted the top workflow-reservation section, missing the recorded 22:41 and 22:54 assignments. The original failed template, 181-second gap and delayed dispatch were retained.

## Repair and review

The corrected selector read both workflow reservations and dated product rows, preserving the delivery ledger across restart and deduplicating only verified delivery and pickup. The workflow skill was updated and its official validation passed. Exact source postimage digest: Unknown in the cited closure.

## Verification

Coordination independently verified actual reservation and release fingerprints, once-only deliveries and five synthetic snapshots including legacy selector miss, unrelated row shifts and restart deduplication. Receipt: 30121D0230498446148EE005B94176E79E5BF985544FD1A15E2C070AD92BEAAD. Warden observed both sections at 23:03:17 and 23:05:48 UTC, then closed on 2026-12-28 at 23:06:59 UTC.

This is a historical closure on the stated inputs and scope, not a current-source pass. Later changed inputs require matching qualification of affected checks. Remaining blocker within this recorded closure: none recorded. Next decisive check: Unknown until an affected input or requirement changes and MAIN releases its reviewed batch.

## History

2026-12-28: missing workflow reservation recognized and corrected; independent controls and actual readback established the scoped closure. No automatic persistence or supervision while stopped was claimed. This historical correction grants no new monitoring or dispatch authority.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
