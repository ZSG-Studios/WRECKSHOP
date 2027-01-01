# WS-226 — Provider identity verification varied by launch mode

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Daybreak

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Some launch modes did not verify that the provider selected for execution matched the reviewed configuration. Warden confirmed the inconsistent verification in source.

## Repair and review

Daybreak made provider identity verification consistent across launch preparation. Networking accepted the corrected launcher, including the later review of `96F63310`. The regression covers a matching provider and refusals for missing, malformed or mismatched selections.

## Verification

The ordinary E terminal run `32285B43` passed 64/64 with the binding case. A later provider change required a matching rerun. Ordinary F terminal `5E30F014` passed 64/64, including `worker-lifetime-hook-binding` receipt `9AC5282B`, on the reviewed launcher `96F63310`, provider `829309B5` and process wrapper `E5ED94C6`. Independent review matched the original case and pins. Companion release-stage cases cover [WS-158](../WS-158/README.md).

## History

- 2026-12-31 — Source acceptance and earlier terminal proof were recorded. The later provider change kept the issue open pending a matching rerun.
- 2027-01-01 — The F receipt superseded D and E for the changed inputs. MAIN approved closure and Warden checked the case and pins.


2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. 5E30F014 finished at 00:54:15 UTC. The saved 3D8FDC9F register recorded this closure at 01:08:22 UTC. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
