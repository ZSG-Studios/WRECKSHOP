# WS-215 — Preserve reliable player actions under server load

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A shared input budget and repeated refusal responses let one active peer crowd out other players’ Take and Release actions. An early correction also disconnected legitimate peers after a temporary delivery stall.

## Repair and review

The [Server repair](../../../game/server/authority/edges.rs) separates peer accounting, bounds repeated refusals and preserves reliable actions when excess input is dropped. It also allows the reviewed transient stalls while still acting on sustained excess. Networking accepted the revised behavior after returning the early version.

## Verification

The post-save ordinary Windows server suite passed 194/194 (master digest prefix `339F0C51`). Five independent leaves covered a flooding peer (`38E3979F`), sustained refused input (`E162335F`), repeated version claims (`30DF96FB`), legitimate stalls (`433ECD4B`), and reliable actions at the per-tick bound (`069C9D52`).

## History

2026-12-31 — The earlier focused and ordinary passes remained historical after a product edit changed the inputs. MAIN accepted closure on the post-save ordinary results.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
