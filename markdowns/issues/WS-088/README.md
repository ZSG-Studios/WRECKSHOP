# WS-088 — FullDisplay normalization needs a reproducible producer

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Review
**Owner** Tooling & Builds
**Next** After MAIN release, exercise the selected FullDisplay producer with ControlExercise present and missing, then verify publication on the credited closed original.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The Full normalization route requires independently bound plan inputs, but the earlier composition omitted the reviewed producer and its fixtures. A clean checkout would have lost them.

## Repair and review

The original Fix A draft is retained in History. The current checkout contains the Full display producer and its registered closed-run control. The installed normalization adapter can publish the independently reviewed analyzer input from a closed FullDisplay original. QA Evidence matched the installed adapter and offline receipts. Exact equivalence to the historical draft is Unknown.

The installed adapter 096509F5 calls session normalization 3ED68B05 and checks the frozen 25/44 comparison before invoking rendering/full_display_input.lua A0F70D0E. The producer can return an error record without failing comparison. Require file and digest in fullDisplayInput independently. The historical review inputs in Repair are distinct from the projected Review object. Its fields are PlanBytes, PlanSha256, OriginalPlan and Application, plus ControlExercise for a selected exercise.

## Verification

Testing's December 31 offline review recorded the current full-display input case at BF33C009. The earlier failed case 966F6846 remains part of the record. The current synthetic positive explicitly omits ControlExercise. A selected five-field pass is Unknown.

Windows offline originals C8562394 and 9374DC8A passed the closed-run and grouped projection checks on matching source pins. Reuse those checks. The selected producer branch remains unproved. The credited FullDisplay run must then supply the pinned review and original role, journal and worker evidence. Require named analyzer-input publication, passing `live-normalize` and `live-compare`, 25 authority rows, 44 recipient rows and all three original cues from the matching run.

The selected five-field check is the earliest missing offline proof. See [Verification](verification.md) for the exact evidence boundary.

## History

2027-01-01 — The grouped fixture passed. The selected exercise projection and live publication remain separate.

2027-01-01 — Prior register entry preserved below in its original order. Earlier dispositions describe the evidence then available.

Fix A is drafted and in review (MAIN). Earlier: Testing 31 Dec, final offline review: `full-display-input-from-closed-run` current (BF33C009). Owed: `observations-and-projection-rows` (builds), `live-normalize` and `live-compare` on a real FullDisplay run. Earlier: TB58 owns durable source and focused registration for the existing PK39 producer. RP54 independently verifies the five-field result and refusals from the held source alone. Actual authorized Full inputs and MAIN integration remain pending. Handoff: Also needs a non-game pass of `launch-fixtures/observations-and-projection-rows`, and on a genuine FullDisplay run passing `live-normalize` and `live-compare` (25 authority rows, 44 recipient rows, the three original cues). `full-display-input-from-closed-run` failed (966F6846, case defect; fix with Rendering & UI).
