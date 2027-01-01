# WS-033 — Include the transitive role launcher in aggregate fixture evidence

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine Suites

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The offline live-fixture aggregate did not include a transitive role launcher input in its pre- and post-run snapshots. The earlier aggregate could not establish custody of that file.

## Repair and review

Engine Suites added the previously omitted role launcher to the watched inputs and reran the aggregate against the frozen ordered expectations. Previously matching standalone results were retained within their own scope.

## Verification

MAIN independently matched both 41-input snapshots, including the added role launcher, with zero drift. The aggregate exited zero with empty stderr, passed 8/8 suites, and matched all 122 ordered rows and four expected summaries. Terminal 45B472BA. Standalone traces retained their own receipts. There was no live result.

## History

2026-12-28 — Earlier omission and direct-route evidence preserved. MAIN accepted at 23:29 UTC. Warden recorded closure at 23:30:56 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
