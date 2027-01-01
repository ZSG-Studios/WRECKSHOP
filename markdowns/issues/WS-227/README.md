# WS-227 — Retain worker failure diagnostics

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Addons & Experiences

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Worker standard error was discarded, and several worker failures lacked a useful cause. The Host could retire a failed worker without retaining the diagnostic needed to explain the failure.

## Repair and review

The Host drains the diagnostic stream and retains a bounded, escaped summary. The worker reports causes for startup, digest, compilation, open, exchange, and trace failures. Silent workers produce no summary. A diagnostic stream that does not close is reported as unavailable. Engine reviewed the final repair. An earlier review found a trace writer return-type mismatch, which was corrected before the accepted version.

## Verification

The December 31 non-diagnostic worker CLI suite (`3FC109E1`) and server suite (`0A16D0F0`, 194/194) were accepted at the recorded snapshot. Cases checked that a live worker names a failure and that the Host retains its diagnostic as one line. Reviewed implementation identifiers include `A4A8CAEC`, `0831DFC1`, and `888F9567`. The independent check matched the recorded inputs at closure.

## History

- 2026-12-31 — Warden recorded MAIN’s closure after Engine review and the matching worker and server results.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
