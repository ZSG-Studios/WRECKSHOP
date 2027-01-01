# WS-281 — Existing-output refusal lost its supervisor terminal

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Startup and Selection, with J04 independent review

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Ordinary Windows B22 run 6CDDFE84 passed 11 selections before selection 12, pin-publication-requires-exact-pending-bytes, failed. The existing-output arm observed native exit 2 and the expected AlreadyExists refusal. The post-exit job census failed with Windows error 5 and no normal terminal record. The observation-failure receipt recorded drained streams, successful stop, an empty post-stop job and no native cleanup failure. The failing Windows API and whether it took the repaired path remain Unknown.

## Repair and review

J13 integrated Windows backend postimage `03437DB1` and updated the two existing census controls. Image lookup for the original child now uses the same error handling as lookup for other job members and retains the original process handle. Recovery from error 5 or 87 requires fresh accounting from the same job, zero active members and a nondecreasing lifetime count. J04 reviewed and released the exact installed source at 14:36:09 UTC on 2027-01-01. [WS-269](../WS-269/README.md) has a similar symptom on a Git snapshot, with a common root still Unknown. [WS-280](../WS-280/README.md) tracks the separate inherited selection Cargo failure.

## Verification

Master A1905DBC, failed selection 8253E820, leaf 02B696E1, native exit receipt 8A0BC259 and observation failure 6391D13F are the original evidence. The changed-pending and exact-pending children recorded normal terminal results inside this failed selector. The later 24 selections were unstarted. Ordinary offline Windows runs 39FA6845 and 2F45ECDD passed all six scoped selections. The existing-output arm retained its refusal and original bytes and produced a normal terminal with closed streams, complete accounting and an empty job. The three observation controls preserved drainage failure, first-error precedence and unavailable accounting. [Verification](verification.md) binds the original receipts and current sources.

## History

- 2027-01-01 · Recorded B22 selection 12 and preserved the 11 earlier passes and 24 unstarted later selections.
- 2027-01-01 · Integrated the shared Windows census error path and updated two registered controls. J04 completed independent source review of all three installed files.

- 2027-01-01 · Warden independently matched both original 3/3 runs, the earlier failure and all current pins before closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
