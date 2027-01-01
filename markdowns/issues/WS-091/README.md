# WS-091 — Refresh the trace helper checks

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds and Reproducibility

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The combined reader pinned an older trace helper. The independently reviewed ordinary Full trace changes failed its strict hash check.

## Repair and review

The repaired trial reader E15BD06A hashes its helpers at startup and rechecks them. Reproducibility reproduced the stale refusal and reviewed both selected roles and the ordinary path. Client accepted the source.

## Verification

Testing & Validation credited launch-fixtures/selected-row-source-change on the original offline batch, result EA529E74. This confirmed refusal of changed helper inputs on the reviewed reader.

## History

- 2026-12-31. Warden recorded offline closure. The stale refusal and repaired result retain their separate source identities.
