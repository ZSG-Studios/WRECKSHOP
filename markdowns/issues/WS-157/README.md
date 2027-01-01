# WS-157 — EarlyMovement confirmation advances past an authored input

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Client
**Next** After MAIN releases an eligible credited Windows EarlyMovement run, bind A’s timing trace to the actual confirmation advance and on-time settlement.

## Finding

QA83 Client A exited 1 at frame 1537 when a single dispatch window advanced the confirmed tick from 2748 to 2756, missing the authored input. The 110.1569 ms app interval followed the deliberate hold and all four failed frame successors in [WS-003](../WS-003/README.md). The cause of late confirmation availability is Unknown.

## Repair and review

MAIN installed the reviewed passive Winit timing source. The earlier audit found that the launch collector omitted the clock trace produced by the client. Shared accepted the correction to publish and hash-pin the clock trace and propagate capture failure. Installed source checked in this review is [collection.lua](../../../tools/pipeline/domains/launch/collection.lua) `9B178CBE428013AB4C3ADC805D048D70FDC66ED498AE6AF2F696AB1BFE9A9C63`, [clock.rs](../../../game/client/play/clock.rs) `AA55783271682F079B1F16B1A4A20D8A11C382E25869774423463246677F6EE7`, and [capture.rs](../../../game/client/play/capture.rs) `E1792A1D746F42914410B3005B32E2FF1F781E451E9A8A3D67721EE88142181E`. CL79, SH54, and NET97 retain their original evidence scope.

## Verification

The original BATCH-R1 capture-failure control passed. The matching Windows native client-inline control also passed in the 77/77 original batch. Its exact result was `DE8E945CE46FC690A0E7FAE9496778CC4C07D30268F234475D90A796376E1AFD` and current case source `914831683B8677127E225F07F5BBB63350F0CE9E217AF98A3B5CDE45524A4F74` matches. The launcher startup-stop failure-preservation control passed in the 67/67 launch-terminal batch, leaf `D0B13B5AB1C5CD43AB674B7639BEB770B2CB6B971E3AEEF5E5DB1F572F13128B`. These receipts support the failure paths. QA83 remains a live failure.

After exact MAIN admission for an eligible ordinary Windows EarlyMovement original, retain the same A attempt and bound timing trace, confirmation advance, and on-time settlement under the unchanged schedule. The diagnostic row 2 can inform attribution. Closure requires an eligible credited original and independent review of the confirmation chronology and settlement.

## History

- 2027-01-01 UTC. Split the preserved issue into its own page and reconciled the current Windows evidence with the independent live-proof mapping. No closure or test release was recorded.

### Prior public intake

**Original finding**

QA83 Client A exited 1 after confirmed tick advanced from 2748 to 2756 in one ordinary dispatch window at frame 1537. The 110.1569 ms app interval came after the deliberate hold and all four failed successor opportunities.

**Original progress and required proof**

MAIN installed the reviewed passive Winit timing source and registered its local patch. Preserve CL79, SH54 and NET97. The cause of late availability remains open and requires original timing and on-time settlement under unchanged rules. Audit: `launch/collection.lua` neither copies nor pins the `<trace>.clock.tsv` written by `play/clock.rs`. Wave 1 (accepted by Shared source review): the clock trace is published and pinned and its failure fails the client. Proof: `native-rust-client-inline/a-failed-clock-trace-fails-the-capture`, `launch-terminal/startup-stop-preserves-failure`. BATCH-R1: `a-failed-clock-trace-fails-the-capture` passed; the live EarlyMovement run remains. Testing today: `startup-stop-preserves-failure` current.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
