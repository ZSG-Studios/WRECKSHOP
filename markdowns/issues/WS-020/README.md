# WS-020 — Frame pose did not match its application sample

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Client and Assets; independent Assets review

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The retained NET37 Contact pose join differed by 7.519 mm against the original 1 mm tolerance.

## Repair and review

The matching CL35/AS21 path was exercised with published EN32 roles and PK30 pins in NET41. AS22 independently joined the selected application and extraction samples to the original rendered frames. Exact individual source correction digest: Unknown in the closure record.

## Verification

Movement frame 205 and Contact frame 5573 both had zero measured difference from their matching original application and extraction samples; both PNG structure checks passed. Warden closed this ordinary frame-pose boundary on 2026-12-28 at 22:53:20 UTC. Full visual acceptance and the missing held render pair remained separate under WS-003.

This is a historical closure on the stated inputs and scope, not a current-source pass. Later changed inputs require matching qualification of affected checks. Remaining blocker within this recorded closure: none recorded. Next decisive check: Unknown until an affected input or requirement changes and MAIN releases its reviewed batch.

## History

2026-12-28: NET37 discrepancy retained; matching NET41 observations and AS22 review established the scoped correction. No current frame or display qualification is asserted.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
