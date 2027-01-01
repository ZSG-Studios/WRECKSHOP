# Repair

[Overview](README.md)

## Recorded finding and cause

A frame-control candidate needed the matching held completion and its immediate valid successor before it could spend a candidate. Missing, crossed or ineligible successor evidence must not count.

## Recorded correction

UI22 requires the exact held frame/recorder/epoch association and a real application sample with both frame numbers advancing by one in that epoch. The focused case covers missing successor, wrong recorder successor, wrong or absent completion and a valid path; strict-pair eligibility rejects a fixed-visit successor. CL32 independently joined the focused tests, UI22/23 builds and NET37 observations.

## Record date

2027-01-01: Preserved from the issue overview without changing original evidence scope. Applicable historical dates and identities remain in the overview and verification record.

## Public change references

Historical target: `game/client/rendering/frame_control.rs`. UI22's reviewed rendering patch identity was `5EA999021A18C0611FB759D5304BC63A36747FE0D2C61063D7134A7B07FE3B96`. Its recorded application changed frame-control bytes from `7B10A383EAC6C73B3DA4DFC714C562152DB6A6613B396569C02A326B289C6899` to `A5FE756241DA71CDF80C88089DAD054B5961B3142BF2DB4640D0400C55C6DABC`. CL32 later reviewed final `9114953086BBBC9079E5745E025B41C0C2978656776CBC657A23B0A06AD449EA` against the builds and observations. These are different checkpoints; the intermediary-to-final exact diff is Unknown here. Preserve that distinction rather than claiming identical bytes. The safe behavioral change is the exact held completion and genuine same-epoch immediate successor requirement; detailed positive/refusal controls are in verification.md. Applied historical state, not a pending patch or a current renderer assertion.
