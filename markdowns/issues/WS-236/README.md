# WS-236 — Launch preflight root-prefix match

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Unknown

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The report questioned why launch preflight treated a process under a name beginning with the private project root as a conflict.

## Repair and review

MAIN confirmed that the prefix match was intentional. The reviewed `launch/preflight.lua` bytes (`9E3EC949`) remained unchanged.

## Verification

Testing & Validation accepted MAIN's decision by reading the `native-prefix` and `later-conflict` cases. Both expected the reported root-prefix conflict. Runtime evidence for the closure is Unknown because no case ran for this decision. If the matching rule changes, recheck those two cases against the revised contract.

## History

2026-12-31 — MAIN classified the behavior as intended, and Warden removed the report from the open register.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
