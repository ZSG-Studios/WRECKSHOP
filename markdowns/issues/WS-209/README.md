# WS-209 — Allow the Host to finish worker shutdown

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server and Addons & Experiences

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The Host waited 500 ms although draining an in-flight exchange and finishing worker shutdown could require 710 ms. Earlier exits during load, cancellation or requested stop also needed to remain observable.

## Repair and review

The reviewed bound includes 5 ms polling, 500 ms exchange cutoff, 100 ms shutdown grace, 5 ms final polling and 100 ms error-stream handling. The Host waits 910 ms including margin. Restoration runs alongside the main stop. Addons & Experiences accepted supervisor 888F9567, live module 31D5E396 and budget control EE5F4201. Session stop was 90EB1E3F.

## Verification

Ordinary native-rust-server 91F93997 passed 188/188, result 2F9580B5, with 512 matching pins. Eight cases covered draining, no child, earlier exit during cancellation, stop after session fault, worst-case wait, crash during stop, death during load and waiting only for a closed pipe. Review 82FA0F4E records the scope.

## History

2026-12-31 — MAIN approved closure after the initial proposal and exit-budget review. The control catches the old wait and missing margin. It cannot detect a new step omitted from STOP_BOUND or cover a blocked Host error stream. Recalculate the bound and recheck stop cases when steps change.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
