# WS-199 — Reject duplicate experience paths

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Discovery keyed experiences by path, so a second record with a different ID could overwrite the first at the same path. The installed manifests had unique paths when the finding was recorded.

## Repair and review

Test Infrastructure added experience-path uniqueness in inventory `C6176708`. The registered `duplicate-experience-path` regression first checks the valid graph, then adds a distinct ID at the existing path and requires the duplicate-path diagnostic. Addons independently verified fixture `E31D694B` and the ordinary result.

## Verification

Windows run `5E170099-B4DB-41B4-80B9-9C4F02385D0F` on `3EE3ACE5` passed 301/301. Master `E4A62FF2`, discovery selection `F640AA60` 95/95 and exact passing leaf `06395F2E`. The earlier supplemental check did not satisfy the ordinary requirement.

## History

- 2026-12-30. Addons independently verified closure evidence at 21:15 UTC. Warden recorded closure at 21:25 UTC, after MAIN confirmed both separate product terminals and released their operators.
