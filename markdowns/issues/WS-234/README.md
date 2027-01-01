# WS-234 — Fail the run when required client evidence is missing

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Client

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A failed write of the trial ledger or clock trace, or a script-load record from a different input, could leave the client path reporting success without the required evidence.

## Repair and review

Trial receipt completion now propagates write failure. Capture rejects an unbound script-load record and propagates clock-trace failure. Shared accepted the changes. Earlier drafts relied on helpers that were absent from the old source; the accepted cases exercise the installed client and trial-client paths.

## Verification

The trial-client case `an-unwritten-trial-ledger-fails-the-run` passed in `C688318A-0AB8-4106-80D7-5A798147376C`. The client-inline cases `a-foreign-script-load-is-refused` and `a-failed-clock-trace-fails-the-capture` passed in `071E092D`. The recorded proof covers these failure paths. Separate live evidence remains with the applicable live issues.

## History

- 2026-12-31 — Warden recorded closure from the three focused results and Shared’s review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
