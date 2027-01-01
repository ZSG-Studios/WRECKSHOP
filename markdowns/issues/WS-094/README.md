# WS-094 — Give the Full fixture independent expectations

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds and Packaging

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The Full fixture derived its expectation from the same projection it checked. Reproducibility reproduced a false pass when projection and annotation changed together.

## Repair and review

The composed fixture embedded fixed expected receipt and annotation values. Installed source 23AE0E8A contains the independently rehashed literals 91D608F7 and 3D04B243.

## Verification

Reproducibility confirmed both changing the projection alone and changing it along with the literal now refused. The synthetic review passed two positives and 21 refusals. Warden independently rehashed the installed literals. Registered suite and live Full evidence remained separate.

## History

- 2026-12-29. Reproducibility verified the corrected synthetic fixture. 2026-12-31. Warden reconciled closure at the installed independent-fixture scope.
