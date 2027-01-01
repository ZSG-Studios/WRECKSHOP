# WS-072 — Restore ordinary action initialization in server trials

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Daybreak

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The selected server trial target failed to compile because the observer omitted initialization for an ordinary action field. The failing run executed zero of its 42 cases.

## Repair and review

Daybreak restored the missing ordinary action initializer in the server trial observer. The focused correction preserved the other 148 frozen inputs.

[Repair](repair.md) · [Review](review.md)

## Verification

The changed server target passed 42/42 at exit zero. The earlier failed compile ran zero cases and remains in the history. Other role and presentation results retained their own scope.

[Verification](verification.md)

## History

Failed on 2026-12-29 at 02:38:18 UTC. The corrected server terminal passed at 02:41:25 UTC; Warden closed the issue at 02:42:24 UTC for this integrated server correction.
