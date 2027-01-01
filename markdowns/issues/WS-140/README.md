# WS-140 — Clear the original Full step-9 gate

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Networking and Daybreak

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

NET88 Full failed at step 9 after B joined. The unique cause of that live failure is Unknown.

## Repair and review

Daybreak found and corrected a concrete publication buffer sizing defect on two corresponding producer paths. DB138's focused memory-boundary controls passed. PK49 and RP74 bound the NET89 attempt to the changed reviewed inputs. The later run also changed the server build, so the live recovery cannot be attributed to one change alone.

## Verification

NET89 cleared the original step-9 gate on the same authored fixture and deadlines. RQ96 and EV84 independently confirmed B's original join and later progress. NET89 later failed at step 15, addon-disabled, which remains separate under WS-142. The original NET88 failed receipt is preserved.

## History

2026-12-29. Warden closed only the original step-9 gate at 10:54:16 UTC, 947.971 seconds to the later actual verdict. No Full acceptance was granted.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
