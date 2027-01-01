# WS-287 — Unreachable Steady presentation wrapper

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** QA · Performance (J32)

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The native rendering analyzer defined a single-client Steady wrapper with no callers. Its only grading path was through the paired reader, which checks original evidence before calling the per-client grader. The optional evidence argument left an unreachable fallback in the grader.

## Repair and review

The paired reader now passes verified evidence directly. Its existing unavailable outcomes still cover missing capture, loss accounting, window-edge coverage and whole-window reference evidence. The game client's separate Steady presentation entry remains in use. Engine and QA Infrastructure independently reviewed the installed cleanup and the offline proof.

## Verification

Ordinary offline Windows run 7CB6480F passed steady-host-trace-closure, presentmon-intervals and presentmon-refusals. All 429 runner input rows and the original analyzer records matched. A later supplemental collector change adds a branch confined to two gameplay cases. Removing only that branch reproduced the original collector digest, and the branch cannot execute for these rendering selectors. [Verification](verification.md) records the original receipts. Live Stage One performance qualification remains in [WS-063](../WS-063/README.md).

## History

- 2027-01-01 · C22 identified the unused wrapper. C24 removed it and its unreachable fallback.
- 2027-01-01 · Engine recorded the scoped verification. Warden matched all three original cases and the independent approval before closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
