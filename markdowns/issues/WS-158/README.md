# WS-158 — Preserve the connection cleanup result in launch reporting

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Daybreak for the provider; MAIN for public launch reporting

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

After Client A exited early in QA83 on 2026-12-29, the connection cleanup phase ended in failure at 14:13:55 UTC. Local process teardown and flag restoration completed later. The original connection cleanup outcome remained unverified.

## Repair and review

Daybreak supplied the provider status observations. MAIN corrected contradictory public launch reporting so the output distinguishes failed, retained and completed phases and preserves the first failure. The follow-up review also identified repeated full input comparisons around individual release operations as a cost in the release path. Warden checked the revised cases and their exact reviewed pins.

## Verification

The historical closure used `private-helper-release-stages` controls `C6F3D9E5` and `B7B3F0A7`, plus release-report and release-stages evidence `5E30F014`. Reviewed implementation and case revisions were `829309B5` and `33AF360A`. MAIN reported roughly 2–3 seconds after the cost change and an 11.4-second worst fallback. These are scoped historical observations. The original failure was not reproduced, and its specific cause and actual connection cleanup completion are unknown.

## History

- 2026-12-29 · QA83 recorded the original failure and the subsequent local teardown separately.
- 2026-12-31 · MAIN accepted the scoped reporting and release-stage correction after Warden checked the original controls and pins.

## Related records

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. 5E30F014 finished at 00:54:15 UTC. The saved 3D8FDC9F register recorded this closure at 01:08:22 UTC. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
