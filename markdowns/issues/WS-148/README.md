# WS-148 — Publication precheck conflated workspace and role outputs

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine Suites

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The role-publication precheck stopped before invocation when ordinary workspace-produced artifacts differed from the preserved published role images. The preserved role outputs still matched their own producer records.

## Repair and review

The recovery tracked raw workspace artifacts and published role artifacts by their actual producers. It verified preserved publication hashes first, then ran and checked the registered server, ordinary client and incompatible-client producers in order. Engine Suites independently matched the original logs, image inventories and 247 frozen input rows `F862E026`. The final ordinary client was restored to its matching publication after the incompatible-client leg.

## Verification

All three historical EN72 role legs exited 0. The verified image identifiers were server `D7E4042A`, ordinary client `C544657E` and incompatible client `E0A235BE`. Warden accepted the historical publication chain after independent Engine Suites review. Later source or input changes require their own affected publication proof.

## History

- 2026-12-29 11:47:53 UTC — The original precheck stopped with zero invocations.
- 2026-12-29 11:48:44–11:50:59 UTC — The corrected producer sequence completed, 180.195 seconds from first precheck stop through final release.
- 2026-12-29 11:53:13 UTC — Engine Suites released the independent verification.
- 2026-12-29 12:23:33 UTC — Warden recorded closure at the historical publication boundary.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
