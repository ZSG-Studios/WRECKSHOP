# WS-270 — Server verification reused a stale Cargo test executable

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

First196 `0A32CFA9` reused server image `793893CD` even though two pinned Rust inputs changed. A true refresh then exposed Rust E0716 in the clean-disconnect test, with zero cases observed.

## Repair and review

[Repair](repair.md) · [Review](review.md)

Tooling & Builds bound reuse to fresh selected Cargo inputs and the actual target handback. Server corrected the temporary cursor lifetime in the clean-disconnect fixture (`40C99B28`). The fresh server dep-info includes the fixture and `peer_timing.rs`. Earlier isolated controls and product runs remained supporting evidence.

## Verification

[Verification](verification.md)

G2C source map `4FC9D8C5` had an ordinary First196 pass (`C66C272E`, master `4BFA0B22`) with 196/196 ordered cases and 214/214 original hashes independently matched. Cargo reported `fresh=false`, replacing the stale image with `A061E5E9` and dep-info `8E777C45`. Trial A3 `B09C40F2` independently matched 27/27 originals and passed 9/9 with a separate rebuilt image `17B384CC`. Both receipts drained and released ownership, and bind freshness token `9AF6E5DB`.

## History

2027-01-01 — Isolated freshness and product proof preceded the qualifying ordinary runs. Warden closed the stale-executable defect at 13:09 UTC. WS-255 live proof remained separate.
