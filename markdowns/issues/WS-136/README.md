# WS-136 — Expired standby recovered on the installed registry

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine & Suites

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

EN63's prospective 1,500-second standby expired before a selected invocation or writer claim. The required installed registry and release had yet to be bound.

## Repair and review

EN64 took the work only after TI96's actual installation and release, with the selected verification bound to 618EE9D9 and the reviewed source prerequisites. This was a handoff recovery and did not change the product.

## Verification

EN64 verified selected server, client and incompatible-client checks at 46/25/25. All six registered commands exited zero and released the target at 10:07:33.054 UTC. Warden checked the standby recovery through WD86. The separate NET87 zero-role failure was preserved.

## History

2026-12-29. EN63's standby ended without a selected start. EN64 picked up at 10:01:48 UTC and Warden closed the standby recovery at 10:21:25 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
