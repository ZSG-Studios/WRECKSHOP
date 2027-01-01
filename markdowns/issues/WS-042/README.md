# WS-042 — Preassign the first writer at shared-input release

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Workflow Coordination

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

A successor could lose the gap between one shared-input consumer releasing and the next reservation binding. Earlier EN45 and PK32 conflicts were retained. PK33 reproduced the race after the first procedural closure.

## Repair and review

MAIN names the exact terminal and explicit input release, preassigns one first writer, and requires a fresh ownership check at pickup. Workflow Coordination installed the reviewed fixture changes only after that release. The workflow skill records the procedure. An automatic cross-process arbiter was proposed only.

## Verification

On the first handoff the preassigned operator began checking 25.9469028 seconds after actual release and ran once without an overlapping consumer. On the reopened handoff the prior owner was verified released at 01:16:59 UTC, Coordination installed nine exact paths at 01:17:05.082, and both registered commands reached actual child terminal. Shared source and Xmake were released at 01:18:36.327. Separate released worker inputs progressed independently.

## History

2026-12-29 00:59:40 UTC: Initial closure, with 53 earlier inert claim controls retained. 01:09:26 UTC: Reopened after the operator correctly declined the new PK33 binding. All nine preimages were unchanged and no command started. 01:19:30 UTC: Warden closed the reopened issue at the observed procedure scope.
