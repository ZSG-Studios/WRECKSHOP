# WS-312 — Verify authored movement checkpoints in the Protocol original

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Gameplay
**Next** Requalify `launch-terminal/protocol-authored-checkpoints` on the current selected input closure under MAIN's release. Then verify all five authored checkpoints and the joined refusal, continuity, on-time B:2 and closure in a fresh released Windows Protocol original.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The final Protocol verifier checks that selected Host, publish and client samples agree with one another. It does not compare the five movement checkpoints to the authored plan. The failed Windows Protocol original retained x0 mm for entry and dwell and x90 mm for exit against authored x10, x10 and x100 mm. It did not reach final Protocol verification. The tick-2763 worker expiry is tracked separately in WS-310, and the role-barrier failure in WS-307.

## Repair and review

The reviewed correction is installed in `tools/pipeline/domains/daybreak/protocol.lua` (`2757D897`). It checks authored position, contacts and ownership across all five checkpoints, binds original Host commits and publications for A baseline, entry and dwell, and takes A owner identity from the closed original admission. Daybreak Evidence independently reviewed the corrected production fixture alongside the existing refusal and continuity checks.

## Verification

Historical Windows x64 batch `F3022606` passed `launch-terminal/protocol-authored-checkpoints`, including all five original-evidence joins in the fixture, 27 refusal controls and the restored positive. Signed verification FINISH `7F8CB983` recorded that scoped pass. The verifier and case unit still match the reviewed bytes. Eleven captured source rows differ on the current selected closure, so current focused verification is pending. A fresh released Windows Protocol original must prove the five genuine checkpoints, refusal, same-original Host and A continuity, on-time ordinary B:2 and semantic process closure.

## History

- 2027-01-01 UTC · MAIN confirmed Warden's WS-312 reservation for Gameplay and Daybreak Lead functional review. Original traces were preserved and the repair and fixture were prepared before source handback.
- 2027-01-01 UTC · Signed repair FINISH `8674811D` recorded the integration. Signed verification FINISH `7F8CB983` retained the scoped offline pass. Current closure and live verification remain open.
