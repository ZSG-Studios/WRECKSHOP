# WS-161 — Bind the timeout fixture before selected-slot writes

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure, Testing & Validation and Workflow Validation

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The selected discovery timeout fixture could write its worker script before binding the selected lease and publish a receipt without rechecking the owned write boundary immediately beforehand. The ordinary and selected cases have distinct admission paths.

## Repair and review

Test Infrastructure corrected the write order in [guest-timeout.lua](../../../tools/tests/suites/discovery/cases/guest-timeout.lua), binding the selected lease before writes and rechecking ownership and the destination immediately before publication. Workflow Validation reviewed the caller and runner, and MAIN recorded independent source clearance.

## Verification

The accepted SLOT-161B Windows offline selected run recorded 119/119, comprising 24 layout and 95 discovery cases, with exit zero. Independent shared verification is `D79144E2`, original terminal `08F98480`. The proof includes the selected slow, partial-output and missing-executable outcomes. The invalid-directory outcome writes no file. A separate scheduling review recorded overlapping private checks, so the result carries functional credit at its recorded scope and no claim of an exclusive timing interval.

## History

- 2026-12-29 · Review identified the selected write-order defect and cleared the caller correction in source.
- 2026-12-30 · Initial diagnostics preserved incomplete child evidence. Ordinary guest-timeout later passed in G7, leaving the selected result due. One selected attempt stopped before layout because its offline helper cache lacked `chrono`.
- 2027-01-01 · The successor passed the selected layout and discovery proof. Shared verification and MAIN's recorded closure superseded the earlier incomplete evidence. A clean interval would require a separately reviewed fresh proof if needed.

2027-01-01 · UTC date correction. The earlier grouped closure ledger and archive metadata attributed closure to 2026-12-31. Selected result `D79144E2` finished at 01:53:10.851970 UTC on 2027-01-01. MAIN accepted the scoped functional proof for closure at 02:10:46 UTC, and Warden's saved register `2E639004` recorded closure by 02:31:02 UTC. Both date fields now use the verified closure day. The recorded timing exception remains unchanged.

## Related records

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
