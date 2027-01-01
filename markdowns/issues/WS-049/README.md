# WS-049 — Lifecycle inventory exceeds the competing admission window

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Voice

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The original inventory traversal took 17.136 seconds against a three-second competing-admission window. Earlier candidates exposed order and stale-snapshot failures. Independent review of the v6 candidate also found a synthetic counterexample if an untracked writer changes an unreserved root during the final refresh and publication.

## Repair and review

Voice installed the exact independently reviewed Tooling v7 composition `07CAB9009BC6764AE472FF3E29EF02EC3C3B78B40B18DB9DF9AA1AC81F0030CB`. It adds fresh ownership-stability checks at activation, documents the remaining ownership assumption, and retains the [WS-054](../WS-054/README.md) guard and prior admission logic. Installed source and test pins were `BAADA64F` and `5C9EC06F`. The retained job was preserved.

## Verification

Voice ran the registered synthetic lifecycle suite once. Warden independently matched both installed pins and log `DF772E13`. Exit was zero with 14 ordered groups, zero warnings, and 16.1467984 seconds elapsed. That result supports the lifecycle correction on the reviewed inputs. Real competing-admission performance was not established.

## History

- 2026-12-29 01:39:36 UTC. Warden closed the installed scoped lifecycle repair. From finding to focused terminal was 3800.318 seconds, and independent pass to terminal was 72.284 seconds. The v6 ownership counterexample remains historical.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
