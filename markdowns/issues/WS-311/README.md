# WS-311 — Match the generated Protocol baseline expectation to B attempt 2

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Gameplay
**Next** Requalify `launch-terminal/protocol-plan-attempt` on the current selected input closure under MAIN's release. Then verify the actual compatible B:2 admission and baseline in the next released Windows Protocol original.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The failed Windows Protocol original's materialized plan labels the expected first compatible B baseline `B:1`. The signal and B start/stop designate attempt 2. The Protocol planner copies the stock ordinary expectation and specializes the step and signal only. The original stopped before B:2 issuance, so this mismatch is not established as a cause of that failure.

## Repair and review

The reviewed one-line correction is installed in `tools/pipeline/domains/daybreak/plan.lua` (`8863E014`). It specializes the copied Protocol expectation to `B:2` and preserves the ordinary stock expectation, authored position, ownership, contacts, deadlines and passive B role. Daybreak Startup independently reviewed the correction and fixture.

## Verification

Historical Windows x64 batch `F3022606` passed `launch-terminal/protocol-plan-attempt`, including production materialization and serialized B:2 readback, the ordinary B:1 control and shared stock. The signed verification FINISH `6516A870` recorded that pass. The planner and case unit still match the reviewed bytes. Eleven captured source rows differ on the current selected closure, so current focused verification is pending. The failed original never admitted B:2. The next released Windows Protocol original must show actual compatible B:2 admission and the authored baseline within the existing cutoff.

## History

- 2027-01-01 UTC · MAIN assigned WS-311 to Gameplay after the plan discrepancy was isolated from the Protocol barrier and movement expiry. Intake recorded on local main before integration.
- 2027-01-01 UTC · Signed repair FINISH `F1FDB28F` recorded the integration. Signed verification FINISH `6516A870` retained the scoped offline pass. Current closure and live verification remain open.
