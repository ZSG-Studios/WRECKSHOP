# WS-041 — Correct stale verification status wording

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The expected-case registry comment and three consumers still described an obsolete workload status.

## Repair and review

Test Infrastructure first changed the registry comment (`B8DD9FAB`), then corrected the three consumer status and comment sites (`44503E92`, `D727DEE9`, `F03B7850`). The changes left all case IDs, counts and keys intact.

## Verification

Warden independently matched the four installed pins, checked scoped whitespace, and found no remaining targeted stale wording. The owner's reverse comparison and parsed equality also preserved registry IDs, counts, keys and token order. This is a documentation and status finding verified by source and data comparison.

## History

2026-12-29 01:29:34 UTC: Registry comment correction verified with three consumer sites still outstanding. 01:34:36 UTC: Warden closed after the three edits landed. Finding to final verification took 3530.86 seconds. No additional suite execution or receipt replay.
