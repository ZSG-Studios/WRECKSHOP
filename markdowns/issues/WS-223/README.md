# WS-223 — Worker limits missed the first guest exchange

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Addons & Experiences

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The worker could ignore the Host's fuel and epoch limits on the first exchange. Its exchange deadline could extend past the Host silence limit.

## Repair and review

Addons & Experiences applied the Host's limits from the first live exchange and added supervisor deadline admission. The temporary first-exchange allowance remained pending guest measurements. Engine reviewed the source and both measurement runs before the scoped closure.

## Verification

The worker suite passed 88/88, including `the-host-limits-bound-each-exchange` and `c5-a-warm-call-gets-the-gameplay-fuel-only`. The server silence-limit refusal passed in `A893A0B6`, with 115 matching pins. The repeat on worker `3A740D74` passed 19/19 and matched the first set of measurements. C# first-call work exceeded its gameplay budget and was assigned to load before live use. Longer measurement and C#/Luau live admission remained separate.

## History

- 2026-12-31 — Engine accepted the first repair in source. MAIN required the measurements and named cases for closure.
- 2027-01-01 — The recorded test and measurement results supported MAIN and Warden closure on the measured inputs.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
