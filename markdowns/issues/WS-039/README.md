# WS-039 — Keep fixture outputs inside the owning run root

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Gameplay, Rendering and Engine Suites

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

ES79 found D29 observation fixture allocations outside the isolated run root at 12:24:20.527 UTC. ES79B established that changing allocation alone conflicted with the planner. The portable migration reopened the issue for distinct case-owned roots and wrong-root refusal.

## Repair and review

The Gameplay and Rendering producers use supplied case-owned work paths for both D29 projections and display readiness. Engine Suites maintained the registered route, Verification independently reviewed it, and MAIN integrated the change. Later H-window edits changed only two fixture row counts and their matching layout total. MAIN checked that allocation, the relevant fixture groups, and wrong-root refusal code stayed byte-equivalent in scope.

## Verification

The original registered proof covered nine installed postimages, 38 input bindings, eight variants, 122 aggregate rows and five summaries, with exact disjoint output and scratch roots. Both child commands exited zero. Teardown separately refused, and the numeric outer caller exit is Unknown. The isolated configuration and cache paths were selected, but the two directories did not materialize. Later proof included 16/16 isolation cases (`3C17271C`), the registered wrong-root refusal, concurrent matched observations (`DF601D32`), and four rendering-frame native passes (`A12D2E8E`) with 130 pins matched. MAIN and Warden confirmed that this proof carried across the row-count-only change, whose affected fixture group and layout checks passed separately.

## History

2026-12-29 01:27:03 UTC: Initial registered-route closure, with a 4974.418-second interval and teardown explicitly outstanding under WS-054. The later migration reopened the isolation proof. 2026-12-31: MAIN and Warden confirmed closure on the portable evidence. WS-150 remains separate.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. A12D2E8E finished at 03:01:48 UTC. The saved B9CDE1FB register recorded this closure by 03:16:30 UTC. These records bound the verified closure to 2027-01-01 UTC.
