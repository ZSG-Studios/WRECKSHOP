# WS-068 — Require a timed original viewer admission

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Evidence

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The viewer-display reader accepted a missing original admission tick. An untimed declaration could incorrectly satisfy the admission prerequisite.

## Repair and review

The reader now requires one genuine positive integer admission tick for each bound original role, strictly before anchor +1214. An untimed declaration can coexist without supplying timing.

[Repair](repair.md) · [Review](review.md)

## Verification

Release QA verified two synthetic positives and seven exact refusals. This closes the numerical reader defect. Full display and the separate denial outcome retain their own live requirements.

[Verification](verification.md)

## History

The original false acceptance was retained on 2026-12-29. Closed at 02:32:22 UTC for synthetic reader behavior. Actual Full display and separate denial outcomes were outside the closure.
