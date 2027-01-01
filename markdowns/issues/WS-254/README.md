# WS-254 — Retire unjoined links and UDP address entries

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Networking

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Links that never joined could retain capacity, and the UDP endpoint could keep remote address entries after their links were gone.

## Repair and review

The game limits unjoined links and retires them at the join deadline. The UDP endpoint removes the address entry when its link closes or is despawned. Daybreak accepted the game-side limit and endpoint source `C576D8A8`. The closure review also records Shared for the Host changes. See the [upstream guide](../../upstreams.md).

## Verification

The Windows Host suite result `0A16D0F0` covered the link limit and a legitimate slow join. The focused endpoint check passed both cases on `C576D8A8`. Warden matched the named cases and pins before subsequent edits. The bound applies between receive passes. The closure retained the limit on what is bounded within one pass. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — MAIN expanded the finding to the endpoint address map and closed it after the repaired verification batch.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. The focused endpoint proof passed before midnight on 2026-12-31. The issue was still open in the 78CF3CFB register read at 00:38:17 UTC and was absent from saved B8CFF8A0 by 00:48:59 UTC. The archive date follows the recorded closure window. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
