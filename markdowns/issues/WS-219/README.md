# WS-219 — Trial Host rejected its own project schema

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A selected trial Host failed at startup because it declared project schema 3 while authority installation and protocol comparison accepted only ordinary schema 1.

## Repair and review

Server made the trial authority and protocol comparison use the trial schema. Networking accepted the source change. The regression exercises the real authority installation path in a debug gameplay-trial build.

## Verification

The ordinary Windows trial-server run `4C64A3A4` passed 9/9. The independent readback tied `trial-host-installs-its-own-schema` receipt `61D38A2E` to the matching native harness and sealed selection. The case accepts the trial schema and matching protocol and refuses ordinary schema 1 in the trial path and mixed-schema comparison. Live Zero and Impaired session acceptance remains separate under [WS-067](../WS-067/README.md) and [WS-077](../WS-077/README.md).

## History

- 2026-12-31 — Wave 1 source accepted, then the ordinary schema case passed. MAIN approved the grouped closure subject to the E runner rerun. The later E register reconciliation recorded WS-219 closed and preserved the original A3 proof.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
