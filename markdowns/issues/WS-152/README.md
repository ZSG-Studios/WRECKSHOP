# WS-152 — Unchanged invalid queue assignments triggered rebalancing

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Workflow Tooling

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

Two identical invalid assignment snapshots could produce a false task delta and rebalance request. Duplicate or unready rows were retained as null assignments, so identical invalid entries were treated as changes. The existing duplicate refusal case did not compare two unchanged invalid snapshots.

## Repair and review

Workflow Tooling compares whether assignment keys exist on both sides before treating null values as a delta. Identical invalid snapshots remain quiet; entry, removal, readiness transitions and legitimate assignment changes remain actionable. Ambiguous assignments still refuse. Warden independently reviewed exact helper and regression hashes `4E2C8E12` and `71E1E86D`. The new `unchanged-invalid` case verifies no delta for repeated invalid views and preserves four genuine transitions.

## Verification

The original TC34 queue regression ended at 12:51:17 UTC with exit 0 and 55/55. Warden independently rehashed the retained log `2FD311E9`. This closes the queue-helper repair only; workflow skill validation is tracked separately under [WS-154](../WS-154/README.md).

## History

- 2026-12-29 12:37:03 UTC — Warden recorded the original static finding.
- 2026-12-29 12:41:58–12:42:55 UTC — Workflow Tooling released the change and Warden completed independent review.
- 2026-12-29 12:53:11 UTC — Warden recorded closure on the 55/55 original, 854.097 seconds after the finding.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
