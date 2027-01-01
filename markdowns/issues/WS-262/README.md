# WS-262 — Recheck expiry before starting a prepared role

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Daybreak

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

A role prepared while its session was valid could reach process start after the session deadline. Original failure receipt `1F450F85` recorded the gap.

## Repair and review

Daybreak added a final deadline check before process start. Shared reviewed the integrated launch-process source `E5ED94C6`.

## Verification

`launch-entry/expired-role-start` passed in `3211ACC1`. The control allowed a start just before the deadline and required refusal at the deadline and after it. Warden checked the named case and source pins before subsequent edits. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — MAIN approved closure after the affected case passed in the repaired verification batch.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. 3211ACC1 finished at 00:06:15 UTC. The saved B8CFF8A0 register excluded this issue by the 00:48:59 UTC readback. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
