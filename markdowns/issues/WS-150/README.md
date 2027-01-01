# WS-150 — Live fixture aggregate expected too few results

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine Suites and Testing & Validation

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The original aggregate expected one observations result and one performance summary. Those producers append named results, so the parent could reject valid producer output or fail to account for every result.

## Repair and review

Engine Suites corrected the historical aggregate and fixture inputs. The portable aggregate in `tools/pipeline/domains/launch/fixtures.lua` declares eight ordered groups with each producer's expected result count and retained transcript. Testing & Validation owned independent verification. Engine Suites confirmed the original aggregate readback, and MAIN accepted closure. Isolated-root evidence remains separate under [WS-039](../WS-039/README.md).

## Verification

Original `launch-fixtures` receipt `C27B4BE5` passed 16/16. Scope controls were retained as `A50D8528`; rejoin, replacement and simulator evidence was recorded as `038C4446`, `DF601D32` and `55F7D681`. The replacement suite requires its matching pin to exercise this case. Earlier G6 P1 receipts covered discovery and contract selections only. The later direct aggregate supplied the missing proof for the recorded inputs.

## History

- 2026-12-29 12:20:42 UTC — Warden recorded the count mismatch.
- 2026-12-29 12:24:20 UTC — Engine Suites released the historical repair, with the combined aggregate still due.
- 2026-12-31 — The closure ledger records the positive aggregate, Engine Suites readback and MAIN acceptance.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. A50D8528 finished at 01:07:41 UTC and 55F7D681 at 00:11:42 UTC. The saved 2E639004 register recorded this closure by 02:31:02 UTC. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
