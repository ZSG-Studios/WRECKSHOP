# WS-138 — Correct the recorded SV76 elapsed time

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Warden

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The SV76 timeline was reported as 18158.4 seconds. Its original READY and release were at 10:08:56 UTC and 10:11:34.4178437 UTC, respectively. The mechanism behind the original erroneous figure is Unknown.

## Repair and review

WD86 corrected the calculation from the unchanged original timestamps using an explicit-offset UTC helper, E460E420. No original owner record or tracked runner was rewritten.

## Verification

The corrected duration is 158.4178437 seconds, 38.4178437 seconds over the target. The focused controls covered fractional seconds, equivalent offset notation and refusal of missing zones, invalid dates, time-only input and inverted chronology.

## History

2026-12-29. Warden closed the clock-record correction at 10:21:25 UTC. The original reported value remains historical evidence of the error.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
