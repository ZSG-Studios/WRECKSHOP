# WS-223 — Worker limits missed the first guest exchange

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Addons & Experiences

**Closed UTC** Unknown

**Archive UTC** 2027-01-01

## Finding

The worker could ignore the Host's fuel and epoch limits on the first exchange. Its exchange deadline could extend past the Host silence limit.

## Repair and review

Addons & Experiences applied the Host's limits from the first live exchange and added supervisor deadline admission. The temporary first-exchange allowance remained pending guest measurements. Engine reviewed the source and both measurement runs before the scoped closure.

## Verification

The worker suite passed 88/88, including `the-host-limits-bound-each-exchange` and `c5-a-warm-call-gets-the-gameplay-fuel-only`. The server silence-limit refusal passed in `A893A0B6`, with 115 matching pins. The repeat on worker `3A740D74` passed 19/19 and matched the first set of measurements. C# first-call work exceeded its gameplay budget and was assigned to load before live use. Longer measurement and C#/Luau live admission remained separate.

## History

- 2026-12-31 — Engine accepted the first repair in source. MAIN required the measurements and named cases for closure.
- 2027-01-01 — The recorded test and measurement results supported MAIN and Warden closure on the measured inputs.

2027-01-01 · Archive date correction. The earlier metadata attributed closure to 2026-12-31. The retained closure proof still marked the issue incomplete at 03:30 UTC on 2027-01-01. Worker receipt `992C057F` finished at 03:17:01.912121 UTC, and the final required Host case `A893A0B6` finished at 03:55:36 UTC, with outer receipt `0E9C073F` confirming exit zero and drained streams. The retained register disposition records closure, but its exact closure day is unproved. Closed UTC remains Unknown; Archive UTC explicitly records initial archive admission on 2027-01-01. The earlier December 31 attribution is superseded without inferring closure from a test timestamp.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
