# WS-101 — Require presenter sources in the layout inventory

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure, Engine Suites and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The proposed receipt adapter and native presenter added three required source files that the layout inventory did not assert.

## Repair and review

Test Infrastructure added the paths and Engine Suites independently verified all three additions and separate missing-file refusals. The portable layout has equivalent required-file checks for presenter, adapter and suite runner.

## Verification

Warden matched the historical three-path review to the portable equivalents and the passing layout selection 8, master 68AFFB37. This result covers the exact original Windows offline layout controls.

## History

- 2026-12-29. Engine Suites accepted the three-path delta. 2026-12-30. Warden closed on the matching portable layout result.
