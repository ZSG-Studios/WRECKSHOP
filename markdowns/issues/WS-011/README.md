# WS-011 — Recorded audit interval accuracy

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Warden

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

Historical audit intervals mixed consecutive recorded rows with a separate omitted tool observation, obscuring the actual delay.

## Repair and review

Warden corrected the intervals to 255 and 151 seconds, retained the omitted 22:11 observation separately, and recorded the next actual 187-second delay. Workflow Coordination independently reviewed the correction and installed workflow guidance. The reviewed historical workflow guidance required consecutive logged UTC observations; it did not invent missed passes.

## Verification

Closed 2026-12-28 22:26:35 UTC. Workflow Coordination passed 7/7, including delayed and omitted-observation controls and all eight installed skill links. Receipt E7A0A041E1A3D8C258AA7F0C35C2E8DDAC663FE6E2232430085CDEB573920AF7. A synthetic recorded-row interval of 450 seconds rejected substitution of an omitted observation that would yield 210 seconds. Raw turn-history reread was not independently performed. No current cadence or automation approval follows from this historical closure.

This is historical closure on the stated inputs, not proof for current changed inputs. No additional check is owed for this closed scope. Only a newly established affected change or regression would require a newly assigned check; unchanged historical checks need not be repeated.

## History

2027-01-01: Created this retained public detail from the hash-joined Warden disposition and scoped original reviews. No individual intake row was available in the historical register inventory. Missing facts remain Unknown. No new execution or reassessment was performed.

Original closure disposition (historical):

2026-12-28 22:26:35 UTC · Closed WS-011. Corrected 255 and 151 seconds, separated the omitted historical 22:11 tool observation, and verified that the first newly calculated audit row recorded the real 187-second delay. Workflow Coordination independently passed 7/7, including synthetic delayed and omitted-observation controls and all eight installed skill links. Receipt E7A0A041E1A3D8C258AA7F0C35C2E8DDAC663FE6E2232430085CDEB573920AF7.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
