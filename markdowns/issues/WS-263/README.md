# WS-263 — Register the gameplay comparison case source

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Testing & Validation

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The `gameplay-compare/unrecorded-subject` registration omitted its companion source from the explicit native-source field. The registered-source check also needed the missing fixture file. Original failure receipt `F0C1A9B0` recorded the gap.

## Repair and review

Testing & Validation added the explicit companion source to the suite registration and added the missing fixture to `layout/registered-sources`. Tooling reviewed the registration and fixture work. Exact reviewed file digests are Unknown.

## Verification

`layout/registered-sources` passed in the Windows `layout` suite, 24/24, result `A50D8528`. Warden checked the named case and matching pins. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — MAIN approved closure on the repaired registration and source-inventory proof.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. A50D8528 finished at 01:07:41 UTC. The saved 3D8FDC9F register recorded this closure at 01:08:22 UTC. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
