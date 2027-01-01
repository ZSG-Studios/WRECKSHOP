# WS-120 — Bind layout checks to the exact contact helper

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure, Engine Suites and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The latest layout inventory omitted the released contact selection helper.

## Repair and review

Test Infrastructure registered the exact helper path. Engine Suites independently verified the path and preserved earlier names, modes and the ten required manifest paths. The first run `48AAFF9B` stopped during fixture setup because its copy omitted a full-suite sibling. The corrected case copies all 20 registered descriptors.

## Verification

The ordinary Windows L120R result passed 1/1 with native and shell exits 0 and 658 matching selection pins under master `2414A975`. The case rejected a same-named wrong-route file and detected stale input after a change to the exact helper. The first failure remains part of the history. Earlier live-route and required-files passes cover their own inventory scope.

## History

- 2026-12-29. TI84 and ES61 reviewed the exact registration.
- 2026-12-30. Following the setup failure, the corrected L120R passed at 16:15:17 UTC and Warden recorded closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
