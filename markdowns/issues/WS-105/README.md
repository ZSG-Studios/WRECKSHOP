# WS-105 — Scope the dedicated role's JSON dependency

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Unknown

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The Stage 1 dependency gate needed to verify that the dedicated role could use a direct JSON dependency while the default client kept its existing direct dependencies. The original intake wording is **Unknown**.

## Repair and review

The verified role graph places one direct `serde_json` 1.0.157 dependency on the dedicated role and leaves the default client without a direct edge. The exact implementation patch and assigned owner are **Unknown**.

## Verification

Release QA independently matched graph `FD4FC226`. The dedicated graph had 804 rows and no forbidden dependencies or type-only exceptions. The default-client graph had 2,071 rows and matched its earlier baseline. Engine and Engine Suites verified the affected native compilation. This closed the historical direct-dependency gate. Any final graph refresh after affected source changes remains separate.

## History

- 2026-12-29. DEP21 role graph exited 0 and the scoped review recorded closure.
- 2026-12-31. Warden reconciled the closure with the earlier review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
