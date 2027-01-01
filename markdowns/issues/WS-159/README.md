# WS-159 — Propagate native launch failures through the outer caller

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Release QA and Startup & Selection

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The original QA83 diagnostic recorded a launch failure, but its wrapper returned zero. A script-local exit-status variable initialized to zero could shadow the status maintained for the native child. The diagnostic's recorded failure remained authoritative.

## Repair and review

Release QA removed the shadowed status and separated the native process exit, the launch result and the outer exit. The adopted operator immediately returns the native nonzero status and skips success-only work. An independent Release QA review matched operator revision `7BE1C3EB` and the launcher manifest to the exact released invocation.

## Verification

D102-E recorded signed exit −1 both from native Xmake and from the immediate outer caller, with no success follow-on. The independent reviewer rehashed original failed result `7015F2E3` and launcher `8E725397`. The result's failure classification was 1; that field is distinct from the native exit value. The diagnostic still failed. The successful check was propagation of that failure, with no ordinary or acceptance credit.

## History

- 2026-12-29 · QA83 exposed the false zero and Release QA prepared the correction.
- 2026-12-30 · An initial review lacked an independently observed outer exit. The original caller terminal supplied the missing signed −1 and Warden closed the propagation issue in the 15:42 UTC handback.
- 2026-12-31 · Warden reconciled the register removal and retained the propagation-only disposition.

## Related records

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
