# WS-239 — Trial routing mismatch fixture uses a stale count

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing & Validation

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The separate-mismatch fixture expected 27 profile files after the profile had grown to 29. Review also found a missing space in the release-check fixture.

## Repair and review

Testing & Validation corrected the fixture, including the missing space. Tooling & Builds reviewed the source and independently confirmed the earlier run before the producer and receipt inputs changed.

## Verification

Warden checked the replacement `launch-trial-routing/separate-mismatch` run `7E75AEAB` and result `50857CAF`. Every retained input pin matched at closure. Further changes to the fixture, trial producer or receipt reader require a matching affected-case result.

## History

2026-12-31 — The initial pass `0166B3C9` (result `0206004F`) supported the first decision. MAIN reopened the issue because a subsequent save changed the pinned trial producer and receipt reader. The replacement passing run above supported the later closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
