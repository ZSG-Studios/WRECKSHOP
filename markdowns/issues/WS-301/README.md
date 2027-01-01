# WS-301 — Bind short wakes across assignment history

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Gameplay

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

A delayed or duplicate bare `Read` or `Check` could resolve a different active assignment on the same thread after the original envelope was released.

## Repair and review

The installed repair retains the bare form for a thread's first envelope and requires a history-unique prefix for later envelopes. Recovery counts released envelopes when deciding whether a keyless lookup is ambiguous. QA Evidence approved the installed sources. The scheduling guide and [dispatch-bundle case](../../../tools/tests/suites/workflow-scheduling/cases/dispatch-bundle.lua) reflect the revised contract.

## Verification

The focused Windows checks passed 2/2 in B7227CBE and 3/3 in 6223F0F8. The full offline scheduler suite A42B1CB3 passed 109/109 with all 163 input digests matched. The bundle controls cover the first bare wake, refusal of a delayed bare wake, recovery by the successor key and refusal for a retired key. [Verification](verification.md) retains the original results.

## History

- 2027-01-01 · Gameplay identified the stale-wake route during Stage 1 source review. MAIN scoped the repair, fixture update and documentation.
- 2027-01-01 · Gameplay recorded independent review and Windows verification. Warden matched the owner handback and original receipts before closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
