# WS-302 — Prior launch receipt rejects an unrelated window

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** QA Infrastructure

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

LIVE-01 staging passed. The carrier observed a pre-existing desktop window outside its process tree and continued. The dependent receipt reader rejected the observation, blocking identity and pin capture before either command started.

## Repair and review

The reviewed reader accepts the exact preserved stage receipt and its independently attributed observation. It retains refusal for an unbound receipt, unexplained or malformed observations, an owned-window stop, failed exit, incomplete stream drainage and nonempty standard error. The prior rejected proposal and original stage receipt remain in [Repair](repair.md) and [Review](review.md).

## Verification

The corrected admission predicate passed 11/11 controls, including two accepts and nine expected refusals. Identity and pin capture each exited zero on the same accepted stage, with all 16 stage files and 104 source records matched. Original terminals are 6A63A9FF, F569DAE8 and 2C497F7C. [Verification](verification.md) records these offline results and their scope.

## History

- 2027-01-01 · QA Infrastructure recorded the false receipt rejection. MAIN retained the passing stage and withdrew the two unstarted commands.
- 2027-01-01 · QA Evidence approved the corrected reader. QA Infrastructure recorded the passes and handed back verification. Warden independently reconciled the original receipts and closed the issue.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
