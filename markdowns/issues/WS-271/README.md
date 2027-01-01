# WS-271 — Launch-terminal stop fixture skipped required role transitions

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Testing & Validation

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Original B23 `3B694DAB` stopped at `startup-stop-preserves-failure` with “Unexpected role operation or attempt.” The fixture jumped from Host-ready to B-start without the passive A start and first baseline. Its exit-path companion also omitted A's clean stop. The remaining 66 launch-terminal, 24 layout and 19 build-cache cases did not start in that original batch.

## Repair and review

[Repair](repair.md) · [Review](review.md)

Testing & Validation restored the A prefix and the ordered A clean stop in `role_checks.lua` (`97EDB990`) and `role_exit_checks.lua` (`19FDDF71`). The fixture still reaches the intended refusal and preserves the original stop failure.

## Verification

[Verification](verification.md)

Rerun `F322EE08-C4F7-42A1-8B73-A9C8A8AB4299` passed 67/67 in order with signed zero exit, drain and release. Independent review joined every case and the corrected first leaf `0BDFE589` to master `15F278D1`, selection `41D060E3` and handback `E34B850F`. Layout and build-cache kept their separately released B24 and B25 evidence.

## History

2027-01-01 — Original failed leaf `81211289` preserved. Warden recorded verified closure at 12:27 UTC from the scoped B23 rerun.
