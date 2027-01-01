# WS-213 — Clean up temporary files after failed server startup

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server, with Shared and Daybreak review

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A failed server startup could leave temporary session files behind. The original error path also lost information about a secondary cleanup failure.

## Repair and review

Server and Shared extended cleanup across the reviewed provisioning, startup and session-loading failure paths, with ownership retained for partial writes. Client and Daybreak reviewed the saved source. The correction keeps the primary startup failure and preserves the cleanup outcome.

## Verification

Eight cleanup cases passed in the original ordinary Windows server suite, 188/188 overall (master digest prefix `2F9580B5`). The closure recorded that all 512 source pins matched at review. Two production startup call sites were reviewed in source only. Forced launcher termination remains a separate issue.

## History

2026-12-31 — The initial repair left early startup and partial-write coverage pending. The final reviewed repair and eight passing controls supported MAIN’s scoped closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
