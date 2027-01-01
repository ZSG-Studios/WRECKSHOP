# WS-278 — Canonical workflow integration

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Workflow MAIN integration, with J07, J34, J41 and J17

**Next** Review and verify the w16 synchronization edges on their released successor, then check current tracker and public archive commands on authorized inputs.

## Finding

J30's startup-free static review found a mismatch between the canonical issue folders and the workflow commands that route and record issue work. The affected boundaries are ready and release records, detail refresh, issue ID selection, and legacy fixture compatibility. Historical operational records can remain readable. New messages for canonical issues must carry pointers and necessary operational fields; issue facts belong in the issue folder.

## Repair and review

J07 changed repair lifecycle commands to use phase-specific issue pointers and receipt identities. J34 constrained desk checkout, messages and handback to operational data and canonical pointers. J41 integrated canonical workspace loading, issue revision checks and index generation. J17 updated CLI and MCP routing to resolve canonical context from both explicit and inferred IDs. The integrated revisions and source links are in [Repair](repair.md) and [Review](review.md). The current workspace revision differs from the earlier J41 and J17 inputs and needs an exact aggregate rebind.

## Verification

No tool startup or runtime reproduction was used for the original diagnosis. Aggregate R1 ended at 14:01:49 UTC on 2027-01-01 with 56 passes and 3 failures. Cargo result D4BD7E20 exited 101 and the supervising command exited -1, drained. Failures were an empty or unexpected History fixture section, a free-form issue request refused by the pointer-only boundary, and a maximum selector set refused by the free-form message length limit. Passing aggregate and real-tracker readback remain due. Verify the complete set on the same checkout and executable. Include a changed-detail refresh, matching and conflicting explicit/inferred IDs, pointer-only ready and release, and rejection of synthetic legacy takeover on a real project. Require original signed terminal evidence and index equality after the real tracker is generated and checked.

R2 terminal EF5E963D verified 58 of 59 cases. All three R1 failures cleared. The remaining test reached its exact issue response, got a null open field and expected true. The corrective RPC branch explicitly sets the open field for the open record. Passing aggregate and current tracker verification remain due.

R3 B4CA4BE2 passed all 71 tests with signed zero and a full drain. The separate build postflight C8700D6D binds accepted executable 89B588D9. These results cover the R3 snapshot. The pending w16 advisory synchronization fixes and current real tracker checks require their own verification.

## History

- 2027-01-01 · J30 identified the integration mismatch by source review.
- 2027-01-01 · J07, J34, J41 and J17 handed back the integrated source. Recorded checked revisions and the outstanding aggregate proof without starting a workflow command.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
