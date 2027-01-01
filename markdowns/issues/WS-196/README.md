# WS-196 — Update the live dispatch layout check

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The `layout/live-dispatch-targets` check failed because it expected the old direct owner preparation call instead of the active dispatch path.

## Repair and review

Test Infrastructure updated the fixture to check the active preparation selector and caller. Startup & Selection and Workflow Validation independently reviewed fixture `F75CEDAB` in source snapshot `7A758A8F`, review `BC5CC567`.

## Verification

The ordinary Windows layout selection `ECC7443B` passed 20/20, including `live-dispatch-targets` leaf `41405E7F`, in run `3D7A885C`. A different selection in that run failed separately.

## History

- 2026-12-30. Preserved the original failure `894ED362` and master `1A405C4D`. Warden closed this issue at 18:00 UTC at layout scope.
